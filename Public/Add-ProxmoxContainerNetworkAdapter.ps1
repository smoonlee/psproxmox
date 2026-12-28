function Add-ProxmoxContainerNetworkAdapter {
    <#
    .SYNOPSIS
    Adds a network adapter to a Proxmox LXC container.

    .DESCRIPTION
    Adds a network adapter, similar to Hyper-V's Add-VMNetworkAdapter. By default it uses the first free slot, is named eth<slot>, connects to vmbr0, and gets its IPv4 address by DHCP. The command refuses a slot or interface name that is already in use. Proxmox applies the change to a running container straight away.

    .PARAMETER VMId
    ID of the container. Accepted from the pipeline by property name, so objects from Get-ProxmoxContainer can be piped in.

    .PARAMETER Node
    Proxmox node the container is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Index
    Network adapter slot, from 0 (net0) to 31 (net31). Defaults to the first free slot.

    .PARAMETER InterfaceName
    Name of the interface inside the container. Defaults to eth<Index>, for example eth1.

    .PARAMETER Bridge
    Bridge to connect the network adapter to. Defaults to vmbr0. Alias: SwitchName.

    .PARAMETER IPAddress
    IPv4 configuration: dhcp (default), manual (configured inside the container), or an address in CIDR form such as 10.0.0.5/24.

    .PARAMETER Gateway
    IPv4 gateway for a static -IPAddress.

    .PARAMETER IPv6Address
    IPv6 configuration: auto (SLAAC), dhcp, manual, or an address in CIDR form such as 2001:db8::5/64.

    .PARAMETER IPv6Gateway
    IPv6 gateway for a static -IPv6Address.

    .PARAMETER VlanId
    VLAN tag for the network adapter.

    .PARAMETER MacAddress
    Fixed MAC address, for example BC:24:11:12:34:56. If omitted, Proxmox generates one.

    .PARAMETER Firewall
    Enable the Proxmox firewall on the network adapter.

    .PARAMETER Mtu
    MTU of the network adapter.

    .PARAMETER RateLimitMbps
    Bandwidth limit of the network adapter, in megabytes per second.

    .PARAMETER PassThru
    Return the new network adapter.

    .EXAMPLE
    Add-ProxmoxContainerNetworkAdapter -VMId 200 -Bridge vmbr1 -VlanId 30

    Adds a network adapter on bridge vmbr1, VLAN 30, that uses DHCP.

    .EXAMPLE
    Add-ProxmoxContainerNetworkAdapter -VMId 200 -Index 1 -IPAddress 192.168.50.10/24 -Gateway 192.168.50.1 -PassThru

    Adds eth1 with a static address and returns it.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('PSProxmox.ContainerNetworkAdapter')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [ValidateRange(0, 31)]
        [int] $Index,

        [ValidatePattern('^[A-Za-z0-9_.-]{1,15}$')]
        [string] $InterfaceName,

        [Alias('SwitchName')]
        [ValidateNotNullOrEmpty()]
        [string] $Bridge = 'vmbr0',

        [ValidatePattern('^(dhcp|manual|\d{1,3}(\.\d{1,3}){3}/\d{1,2})$')]
        [string] $IPAddress = 'dhcp',

        [string] $Gateway,

        [ValidatePattern('^(auto|dhcp|manual|[0-9A-Fa-f:]+/\d{1,3})$')]
        [string] $IPv6Address,

        [string] $IPv6Gateway,

        [ValidateRange(1, 4094)]
        [int] $VlanId,

        [ValidatePattern('^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$')]
        [string] $MacAddress,

        [switch] $Firewall,

        [ValidateRange(64, 65535)]
        [int] $Mtu,

        [ValidateRange(0.001, 1000000)]
        [double] $RateLimitMbps,

        [switch] $PassThru
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        $config = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/nodes/$resolvedNode/lxc/$VMId/config"
        $existing = @($config.PSObject.Properties | Where-Object Name -Match '^net\d+$')

        $slot = if ($PSBoundParameters.ContainsKey('Index')) {
            $Index
        }
        else {
            0..31 | Where-Object { -not $config.PSObject.Properties["net$_"] } | Select-Object -First 1
        }
        if ($null -eq $slot) {
            throw "Container $VMId already has the maximum of 32 network adapters."
        }
        $key = "net$slot"
        if ($config.PSObject.Properties[$key]) {
            throw "Container $VMId already has a network adapter at $key. Use Set-ProxmoxContainerNetworkAdapter to change it or pick another -Index."
        }

        $name = if ($InterfaceName) { $InterfaceName } else { "eth$slot" }
        $nameInUse = $existing | Where-Object { (ConvertFrom-ProxmoxContainerPropertyString -Value $_.Value -DefaultKey name)['name'] -eq $name }
        if ($nameInUse) {
            throw "Container $VMId already has an interface named '$name' ($($nameInUse[0].Name)). Use -InterfaceName to choose another name."
        }

        $options = [ordered]@{
            name = $name
            bridge = $Bridge
            hwaddr = $MacAddress
            ip = $IPAddress
            gw = $Gateway
            ip6 = $IPv6Address
            gw6 = $IPv6Gateway
            tag = if ($PSBoundParameters.ContainsKey('VlanId')) { $VlanId } else { $null }
            firewall = if ($Firewall) { 1 } else { $null }
            mtu = if ($PSBoundParameters.ContainsKey('Mtu')) { $Mtu } else { $null }
            rate = if ($PSBoundParameters.ContainsKey('RateLimitMbps')) { $RateLimitMbps.ToString([cultureinfo]::InvariantCulture) } else { $null }
        }
        $value = ConvertTo-ProxmoxContainerPropertyString -Options $options -DefaultKey ''

        if ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId/$key", "Add container network adapter ($value)")) {
            Update-ProxmoxContainerConfig -Connection $resolvedConnection -Node $resolvedNode -VMId $VMId -Body @{ $key = $value } -Confirm:$false

            if ($PassThru) {
                Get-ProxmoxContainerNetworkAdapter -VMId $VMId -Node $resolvedNode -Connection $resolvedConnection | Where-Object Name -EQ $key
            }
        }
    }
}
