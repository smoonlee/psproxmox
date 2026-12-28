function New-ProxmoxSdnVnet {
    <#
    .SYNOPSIS
    Creates a Proxmox SDN VNet.

    .DESCRIPTION
    Creates a virtual network in a zone. After Submit-ProxmoxSdnChange, it appears on each node of the zone as a bridge with the VNet's name that guests can use, for example with Add-ProxmoxVMNetworkAdapter -Bridge <name>. The change is pending until you apply it with Submit-ProxmoxSdnChange.

    .PARAMETER Name
    Name of the VNet, which becomes the bridge name: 2 to 8 lowercase letters and digits, starting with a letter.

    .PARAMETER Zone
    Zone the VNet belongs to.

    .PARAMETER Tag
    VLAN tag (Vlan and Qinq zones) or VXLAN network identifier (Vxlan and Evpn zones). Not used in Simple zones.

    .PARAMETER Alias
    Friendly description shown in the Proxmox web UI.

    .PARAMETER VlanAware
    Let guests send their own VLAN-tagged traffic through the VNet.

    .PARAMETER IsolatePorts
    Stop guests on the VNet from talking to each other directly; they can only reach the uplink.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER PassThru
    Return the created VNet, including its pending state.

    .EXAMPLE
    New-ProxmoxSdnVnet -Name vlan20 -Zone lab -Tag 20 -Alias Servers
    Submit-ProxmoxSdnChange -Wait
    Add-ProxmoxVMNetworkAdapter -VMId 101 -Bridge vlan20

    Creates VLAN 20 as a VNet, applies it, and connects VM 101 to it.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('PSProxmox.SdnVnet')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [ValidatePattern('^[a-z][a-z0-9]{1,7}$', ErrorMessage = "'{0}' isn't a valid VNet name. Use 2 to 8 lowercase letters and digits, starting with a letter.")]
        [string] $Name,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] $Zone,

        [ValidateRange(1, 16777215)]
        [int] $Tag,

        [ValidateNotNullOrEmpty()]
        [string] $Alias,

        [switch] $VlanAware,

        [switch] $IsolatePorts,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [switch] $PassThru
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection

        $body = @{ vnet = $Name; zone = $Zone }
        if ($PSBoundParameters.ContainsKey('Tag')) { $body.tag = $Tag }
        if ($Alias) { $body.alias = $Alias }
        if ($VlanAware) { $body.vlanaware = $true }
        if ($IsolatePorts) { $body['isolate-ports'] = $true }

        if ($PSCmdlet.ShouldProcess($Name, "Create SDN VNet in zone $Zone (pending until Submit-ProxmoxSdnChange)")) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path '/cluster/sdn/vnets' -Body $body | Out-Null
            if ($PassThru) {
                Get-ProxmoxSdnVnet -Name $Name -Pending -Connection $resolvedConnection
            }
        }
    }
}
