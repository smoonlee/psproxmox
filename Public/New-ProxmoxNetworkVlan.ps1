function New-ProxmoxNetworkVlan {
    <#
    .SYNOPSIS
    Creates a VLAN interface on a Proxmox node.

    .DESCRIPTION
    Creates a host VLAN interface, for example to give the node an address in a storage or management VLAN. Name it <device>.<tag> (vmbr0.20), vlan<tag> with -RawDevice (vlan20), or any name with -VlanId and -RawDevice. VM network cards don't need this; set their VLAN with Set-ProxmoxVMNetworkAdapter on a VLAN-aware bridge. The change is pending until you apply it with Submit-ProxmoxNetworkChange (or discard it with Undo-ProxmoxNetworkChange).

    .PARAMETER Name
    Name of the VLAN interface: <device>.<tag> such as vmbr0.20, vlan<tag> such as vlan20, or a custom name.

    .PARAMETER Node
    Node to create the VLAN on. Defaults to the connection's default node.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER VlanId
    VLAN tag, 1 to 4094. Required for custom names; must match the tag in the name otherwise.

    .PARAMETER RawDevice
    Interface the VLAN runs on, for example vmbr0 or bond0. Required for vlan<tag> and custom names.

    .PARAMETER CIDR
    IPv4 address of the host in the VLAN, in CIDR form such as 10.0.20.5/24.

    .PARAMETER Gateway
    IPv4 default gateway. Requires -CIDR.

    .PARAMETER Comment
    Comment for the interface.

    .PARAMETER Autostart
    Start the interface when the node boots. Defaults to true.

    .PARAMETER PassThru
    Return the new interface.

    .EXAMPLE
    New-ProxmoxNetworkVlan -Name vmbr0.20 -CIDR 10.0.20.5/24 -Comment Storage

    Gives the node an address in VLAN 20 on vmbr0.

    .EXAMPLE
    New-ProxmoxNetworkVlan -Name vlan30 -RawDevice bond0

    Creates VLAN 30 on bond0.

    .EXAMPLE
    New-ProxmoxNetworkVlan -Name mgmt -VlanId 40 -RawDevice vmbr0 -CIDR 10.0.40.5/24

    Creates VLAN 40 with a custom interface name.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('PSProxmox.NetworkInterface')]
    param(
        [Parameter(Mandatory)]
        [ValidatePattern('^[a-zA-Z][a-zA-Z0-9_.-]{0,14}$')]
        [string] $Name,

        [string] $Node,

        [object] $Connection,

        [ValidateRange(1, 4094)]
        [int] $VlanId,

        [ValidatePattern('^[a-zA-Z][a-zA-Z0-9_.-]{0,14}$')]
        [string] $RawDevice,

        [ValidatePattern('^\d{1,3}(\.\d{1,3}){3}/\d{1,2}$')]
        [string] $CIDR,

        [ValidatePattern('^\d{1,3}(\.\d{1,3}){3}$')]
        [string] $Gateway,

        [string] $Comment,

        [bool] $Autostart = $true,

        [switch] $PassThru
    )

    if ($Gateway -and -not $CIDR) {
        throw '-Gateway requires -CIDR.'
    }

    $body = @{
        iface = $Name
        type = 'vlan'
        autostart = $Autostart
    }

    if ($Name -match '^(?<raw>.+)\.(?<id>\d+)$') {
        # Names such as vmbr0.20 or eno1.20 already contain the parent device and VLAN tag.
        $nameId = [int] $Matches['id']
        $nameRaw = $Matches['raw']
        if ($PSBoundParameters.ContainsKey('VlanId') -and $VlanId -ne $nameId) {
            throw "-VlanId $VlanId doesn't match the VLAN tag $nameId in the name '$Name'."
        }
        if ($RawDevice -and $RawDevice -ne $nameRaw) {
            throw "-RawDevice '$RawDevice' doesn't match the device '$nameRaw' in the name '$Name'."
        }
        if ($nameId -lt 1 -or $nameId -gt 4094) {
            throw "The VLAN tag in '$Name' must be between 1 and 4094."
        }
    }
    elseif ($Name -match '^vlan(?<id>\d+)$') {
        $nameId = [int] $Matches['id']
        if ($PSBoundParameters.ContainsKey('VlanId') -and $VlanId -ne $nameId) {
            throw "-VlanId $VlanId doesn't match the VLAN tag $nameId in the name '$Name'."
        }
        if ($nameId -lt 1 -or $nameId -gt 4094) {
            throw "The VLAN tag in '$Name' must be between 1 and 4094."
        }
        if (-not $RawDevice) {
            throw "-RawDevice is required for a VLAN named '$Name', for example -RawDevice vmbr0."
        }
        $body['vlan-raw-device'] = $RawDevice
    }
    else {
        if (-not $PSBoundParameters.ContainsKey('VlanId') -or -not $RawDevice) {
            throw "A VLAN with a custom name such as '$Name' requires -VlanId and -RawDevice. Alternatively name it <device>.<tag> (for example vmbr0.20) or vlan<tag>."
        }
        $body['vlan-id'] = $VlanId
        $body['vlan-raw-device'] = $RawDevice
    }

    $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
    $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection

    if ($CIDR) { $body.cidr = $CIDR }
    if ($Gateway) { $body.gateway = $Gateway }
    if ($Comment) { $body.comments = $Comment }

    if ($PSCmdlet.ShouldProcess("$resolvedNode/$Name", 'Create VLAN interface (pending until Submit-ProxmoxNetworkChange)')) {
        Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path "/nodes/$resolvedNode/network" -Body $body | Out-Null

        if ($PassThru) {
            $interface = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/nodes/$resolvedNode/network/$([uri]::EscapeDataString($Name))"
            ConvertTo-ProxmoxNetworkInterface -InputObject $interface -Node $resolvedNode -Connection $resolvedConnection -Name $Name
        }
    }
}
