function New-ProxmoxContainer {
    <#
    .SYNOPSIS
    Creates a Proxmox LXC container.

    .DESCRIPTION
    Creates a container from a template. Containers are unprivileged with nesting enabled by default, like containers created in the Proxmox web UI, and get their address by DHCP unless -IPAddress is given. Find templates with Get-ProxmoxContainerTemplate.

    .PARAMETER VMId
    ID for the new container. Defaults to the next free ID in the cluster.

    .PARAMETER Name
    Host name of the container.

    .PARAMETER Node
    Node to create the container on. Defaults to the connection's default node.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Template
    Volume ID of the container template, for example local:vztmpl/debian-12-standard_12.7-1_amd64.tar.zst. Alias: OSTemplate.

    .PARAMETER Storage
    Storage for the root disk, for example local-lvm.

    .PARAMETER DiskSizeBytes
    Size of the root disk, for example 8GB. Must be a whole number of gigabytes. Defaults to 8 GB.

    .PARAMETER ProcessorCount
    Number of CPU cores. Defaults to 1.

    .PARAMETER MemoryStartupBytes
    Memory, for example 1GB. Defaults to 512 MB.

    .PARAMETER SwapBytes
    Swap, for example 512MB. Defaults to 512 MB.

    .PARAMETER Password
    Root password.

    .PARAMETER SshPublicKey
    SSH public keys for root.

    .PARAMETER Bridge
    Bridge for eth0. Defaults to vmbr0. Alias: SwitchName.

    .PARAMETER VlanId
    VLAN tag for eth0.

    .PARAMETER MacAddress
    Fixed MAC address for eth0. If omitted, Proxmox generates one.

    .PARAMETER IPAddress
    IP configuration for eth0: dhcp (default), manual, or an address in CIDR form such as 10.0.0.5/24.

    .PARAMETER Gateway
    Gateway for a static -IPAddress.

    .PARAMETER NameServer
    DNS servers for the container.

    .PARAMETER SearchDomain
    DNS search domain for the container.

    .PARAMETER Firewall
    Enable the Proxmox firewall on eth0.

    .PARAMETER Privileged
    Create a privileged container. Unprivileged containers are safer and the default.

    .PARAMETER Nesting
    Enable nesting, which systemd-based distributions need in unprivileged containers. On by default for unprivileged containers; use -Nesting:$false to turn it off.

    .PARAMETER Description
    Notes for the container. Alias: Notes.

    .PARAMETER Tag
    Proxmox tags for the container.

    .PARAMETER Start
    Start the container after creating it.

    .PARAMETER Wait
    Wait for the container to be created.

    .PARAMETER TimeoutSeconds
    Maximum time to wait. Defaults to 600 seconds.

    .EXAMPLE
    $template = Get-ProxmoxContainerTemplate -Name 'debian-12-standard*'
    New-ProxmoxContainer -Name ct01 -Template $template.VolumeId -Storage local-lvm -Password (Read-Host -AsSecureString) -Start -Wait

    Creates and starts a Debian container that gets its address by DHCP.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [int] $VMId,

        [Parameter(Mandatory)]
        [string] $Name,

        [string] $Node,

        [object] $Connection,

        [Parameter(Mandatory)]
        [Alias('OSTemplate')]
        [string] $Template,

        [Parameter(Mandatory)]
        [string] $Storage,

        [ValidateRange(1GB, 64TB)]
        [long] $DiskSizeBytes = 8GB,

        [ValidateRange(1, 1024)]
        [int] $ProcessorCount = 1,

        [ValidateRange(16MB, 4TB)]
        [long] $MemoryStartupBytes = 512MB,

        [ValidateRange(0, 4TB)]
        [long] $SwapBytes = 512MB,

        [securestring] $Password,

        [string[]] $SshPublicKey,

        [Alias('SwitchName')]
        [string] $Bridge = 'vmbr0',

        [int] $VlanId,

        [string] $MacAddress,

        [string] $IPAddress = 'dhcp',

        [string] $Gateway,

        [string[]] $NameServer,

        [string] $SearchDomain,

        [switch] $Firewall,

        [switch] $Privileged,

        [switch] $Nesting,

        [Alias('Notes')]
        [string] $Description,

        [string[]] $Tag,

        [switch] $Start,

        [switch] $Wait,

        [int] $TimeoutSeconds = 600
    )

    if ($DiskSizeBytes % 1GB -ne 0) {
        throw '-DiskSizeBytes must be a whole number of gigabytes, for example 8GB.'
    }
    if ($Template -notmatch ':vztmpl/') {
        throw "'$Template' isn't a container template volume ID such as local:vztmpl/debian-12-standard_12.7-1_amd64.tar.zst. See Get-ProxmoxContainerTemplate."
    }

    $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
    $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection

    if (-not $PSBoundParameters.ContainsKey('VMId') -or $VMId -le 0) {
        $VMId = Get-ProxmoxNextVMId -Connection $resolvedConnection
    }
    elseif (-not (Test-ProxmoxVMIdAvailable -Connection $resolvedConnection -VMId $VMId)) {
        throw "VMId $VMId is already in use."
    }

    $network = @("name=eth0", "bridge=$Bridge")
    if ($MacAddress) { $network += "hwaddr=$MacAddress" }
    if ($IPAddress) { $network += "ip=$IPAddress" }
    if ($Gateway) { $network += "gw=$Gateway" }
    if ($PSBoundParameters.ContainsKey('VlanId')) { $network += "tag=$VlanId" }
    if ($Firewall) { $network += 'firewall=1' }

    $body = @{
        vmid = $VMId
        hostname = $Name
        ostemplate = $Template
        rootfs = "$Storage`:$([int] ($DiskSizeBytes / 1GB))"
        cores = $ProcessorCount
        memory = ConvertTo-ProxmoxMegabyte -Bytes $MemoryStartupBytes -ParameterName MemoryStartupBytes
        swap = ConvertTo-ProxmoxMegabyte -Bytes $SwapBytes -ParameterName SwapBytes
        net0 = $network -join ','
        unprivileged = -not $Privileged
        start = [bool] $Start
    }

    # Like the Proxmox web UI, enable nesting for unprivileged containers so systemd-based distributions run properly.
    $useNesting = if ($PSBoundParameters.ContainsKey('Nesting')) { [bool] $Nesting } else { -not $Privileged }
    if ($useNesting) { $body.features = 'nesting=1' }

    if ($Password) { $body.password = ConvertTo-ProxmoxPlainText -SecureString $Password }
    if ($SshPublicKey) { $body['ssh-public-keys'] = (@($SshPublicKey | ForEach-Object { $_.Trim() } | Where-Object { $_ }) -join "`n") }
    Add-ProxmoxVMConfigParameter -Body $body -Parameters @{
        nameserver = if ($NameServer) { $NameServer -join ' ' } else { $null }
        searchdomain = $SearchDomain
        description = $Description
        tags = if ($Tag) { ($Tag | Where-Object { $_ }) -join ';' } else { $null }
    }

    if ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId", "Create container '$Name' from $Template")) {
        $upid = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path "/nodes/$resolvedNode/lxc" -Body $body
        $task = $null
        if ($Wait -and $upid) {
            $task = Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $resolvedNode -UPID $upid -TimeoutSeconds $TimeoutSeconds
        }

        $result = [pscustomobject]@{
            PSTypeName = 'PSProxmox.ContainerCreateResult'
            VMId = $VMId
            Name = $Name
            Node = $resolvedNode
            UPID = $upid
            Connection = $resolvedConnection.Id
        }
        if ($task) {
            $result | Add-Member -NotePropertyName Task -NotePropertyValue $task
        }
        $result
    }
}