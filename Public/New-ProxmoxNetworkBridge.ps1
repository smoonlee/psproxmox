function New-ProxmoxNetworkBridge {
    <#
    .SYNOPSIS
    Creates a Linux bridge on a Proxmox node.

    .DESCRIPTION
    Creates a Linux bridge, the Proxmox equivalent of a Hyper-V virtual switch. With -Ports it is connected to physical network cards or bonds (like an external switch); without ports it is internal to the node. The change is pending until you apply it with Submit-ProxmoxNetworkChange (or discard it with Undo-ProxmoxNetworkChange).

    .PARAMETER Name
    Name of the bridge, usually vmbr followed by a number, for example vmbr1.

    .PARAMETER Node
    Node to create the bridge on. Defaults to the connection's default node.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Ports
    Network cards or bonds to add to the bridge, for example eno2. Each port can only be used by one bridge.

    .PARAMETER CIDR
    IPv4 address of the host on the bridge, in CIDR form such as 10.0.0.10/24.

    .PARAMETER Gateway
    IPv4 default gateway. Requires -CIDR. Only one interface on a node can have a default gateway.

    .PARAMETER CIDR6
    IPv6 address of the host on the bridge, in CIDR form such as 2001:db8::10/64.

    .PARAMETER Gateway6
    IPv6 default gateway. Requires -CIDR6.

    .PARAMETER VlanAware
    Make the bridge VLAN aware, so VM network cards can use VLAN tags on it.

    .PARAMETER Autostart
    Start the bridge when the node boots. Defaults to true.

    .PARAMETER Comment
    Comment for the bridge.

    .PARAMETER Mtu
    MTU of the bridge, for example 9000 for jumbo frames.

    .PARAMETER PassThru
    Return the new bridge.

    .EXAMPLE
    New-ProxmoxNetworkBridge -Name vmbr1 -Ports eno2 -VlanAware -Comment 'VM traffic'
    Submit-ProxmoxNetworkChange

    Creates a VLAN-aware bridge on eno2 and applies the change.

    .EXAMPLE
    New-ProxmoxNetworkBridge -Name vmbr9 -Comment 'Internal only'

    Creates a bridge without physical ports, like an internal Hyper-V switch.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('PSProxmox.NetworkInterface')]
    param(
        [Parameter(Mandatory)]
        [ValidatePattern('^[a-zA-Z][a-zA-Z0-9_]{0,14}$')]
        [string] $Name,

        [string] $Node,

        [object] $Connection,

        [string[]] $Ports,

        [ValidatePattern('^\d{1,3}(\.\d{1,3}){3}/\d{1,2}$')]
        [string] $CIDR,

        [ValidatePattern('^\d{1,3}(\.\d{1,3}){3}$')]
        [string] $Gateway,

        [ValidatePattern('^[0-9a-fA-F:.]+/\d{1,3}$')]
        [string] $CIDR6,

        [ValidatePattern('^[0-9a-fA-F:.]+$')]
        [string] $Gateway6,

        [switch] $VlanAware,

        [bool] $Autostart = $true,

        [string] $Comment,

        [ValidateRange(1280, 65520)]
        [int] $Mtu,

        [switch] $PassThru
    )

    if ($Gateway -and -not $CIDR) {
        throw '-Gateway requires -CIDR.'
    }
    if ($Gateway6 -and -not $CIDR6) {
        throw '-Gateway6 requires -CIDR6.'
    }

    $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
    $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection

    $body = @{
        iface = $Name
        type = 'bridge'
        autostart = $Autostart
    }
    $portNames = @($Ports | Where-Object { $_ })
    # Proxmox expects bridge ports separated by spaces, not commas.
    if ($portNames.Count) { $body.bridge_ports = $portNames -join ' ' }
    if ($CIDR) { $body.cidr = $CIDR }
    if ($Gateway) { $body.gateway = $Gateway }
    if ($CIDR6) { $body.cidr6 = $CIDR6 }
    if ($Gateway6) { $body.gateway6 = $Gateway6 }
    if ($VlanAware) { $body.bridge_vlan_aware = $true }
    if ($Comment) { $body.comments = $Comment }
    if ($PSBoundParameters.ContainsKey('Mtu')) { $body.mtu = $Mtu }

    if ($PSCmdlet.ShouldProcess("$resolvedNode/$Name", 'Create network bridge (pending until Submit-ProxmoxNetworkChange)')) {
        Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path "/nodes/$resolvedNode/network" -Body $body | Out-Null

        if ($PassThru) {
            $interface = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/nodes/$resolvedNode/network/$([uri]::EscapeDataString($Name))"
            ConvertTo-ProxmoxNetworkInterface -InputObject $interface -Node $resolvedNode -Connection $resolvedConnection -Name $Name
        }
    }
}
