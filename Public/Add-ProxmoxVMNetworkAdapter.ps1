function Add-ProxmoxVMNetworkAdapter {
    <#
    .SYNOPSIS
    Adds a network card to a Proxmox virtual machine.

    .DESCRIPTION
    Adds a network card in the slot given by -Index.

    .PARAMETER VMId
    ID of the virtual machine. Accepted from the pipeline by property name, so objects from Get-ProxmoxVM and similar commands can be piped in.

    .PARAMETER Node
    Proxmox node the VM is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Index
    Network card slot, from 0 (net0) to 31 (net31). Defaults to 0.

    .PARAMETER Bridge
    Bridge to connect the network card to, for example vmbr0. Defaults to vmbr0.

    .PARAMETER Model
    Network card model: VirtIO (default), E1000, E1000E, RTL8139, or VMXNET3.

    .PARAMETER VlanId
    VLAN tag for the network card.

    .PARAMETER MacAddress
    Fixed MAC address. If omitted, Proxmox generates one.

    .PARAMETER Firewall
    Enable the Proxmox firewall on the network card.

    .PARAMETER Mtu
    MTU of the network card.

    .PARAMETER RateLimitMbps
    Bandwidth limit of the network card, in megabytes per second.

    .PARAMETER Trunks
    VLAN IDs allowed on the network card when it is used as a trunk port.

    .PARAMETER LinkDown
    Create the network card disconnected.

    .PARAMETER Wait
    Wait for the Proxmox task to finish and return its final status, instead of returning the task ID (UPID) straight away.

    .PARAMETER TimeoutSeconds
    Maximum time to wait when -Wait is used. Defaults to 600 seconds.

    .EXAMPLE
    Add-ProxmoxVMNetworkAdapter -VMId 101 -Index 1 -Bridge vmbr1 -VlanId 30

    Adds net1 on bridge vmbr1, VLAN 30.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [ValidateRange(0, 31)]
        [int] $Index = 0,

        [string] $Bridge = 'vmbr0',

        [ValidateSet('VirtIO', 'E1000', 'E1000E', 'RTL8139', 'VMXNET3')]
        [string] $Model = 'VirtIO',

        [int] $VlanId,

        [string] $MacAddress,

        [switch] $Firewall,

        [int] $Mtu,

        [double] $RateLimitMbps,

        [int[]] $Trunks,

        [switch] $LinkDown,

        [switch] $Wait,

        [int] $TimeoutSeconds = 600
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        $adapterParameters = @{
            Model = $Model
            Bridge = $Bridge
            Firewall = $Firewall
            LinkDown = $LinkDown
        }
        foreach ($parameterName in 'VlanId', 'MacAddress', 'Mtu', 'RateLimitMbps', 'Trunks') {
            if ($PSBoundParameters.ContainsKey($parameterName)) {
                $adapterParameters[$parameterName] = $PSBoundParameters[$parameterName]
            }
        }

        $body = @{ "net$Index" = Format-ProxmoxNetworkAdapter @adapterParameters }
        if ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId/net$Index", 'Add Proxmox VM network adapter')) {
            $upid = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Put -Path "/nodes/$resolvedNode/qemu/$VMId/config" -Body $body
            if ($Wait -and $upid) {
                Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $resolvedNode -UPID $upid -TimeoutSeconds $TimeoutSeconds
            }
            else {
                $upid
            }
        }
    }
}
