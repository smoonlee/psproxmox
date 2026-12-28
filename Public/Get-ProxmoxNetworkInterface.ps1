function Get-ProxmoxNetworkInterface {
    <#
    .SYNOPSIS
    Gets the network interfaces of a Proxmox node.

    .DESCRIPTION
    Lists the host network configuration of a node: physical network cards, bonds, Linux bridges, VLANs, and Open vSwitch interfaces, similar to Get-NetAdapter and Get-VMSwitch on a Hyper-V host. The list includes changes that are not applied yet. Proxmox reports pending changes only as one text diff for the whole node, which PSProxmox can't read yet, so PendingChanges is always empty; check the Network page of the node in the web UI to see the diff.

    .PARAMETER Node
    Node to use. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Name
    Only return interfaces with this name. Supports wildcards, for example vmbr*.

    .PARAMETER Type
    Only return interfaces of this type: eth, bond, bridge, vlan, alias, OVSBridge, OVSBond, OVSPort, OVSIntPort, fabric, vnet, any_bridge (Linux and OVS bridges, including SDN VNets), or any_local_bridge.

    .EXAMPLE
    Get-ProxmoxNetworkInterface

    Lists all interfaces on the default node.

    .EXAMPLE
    Get-ProxmoxNetworkInterface -Node pve02 -Type bridge

    Lists the bridges on pve02.

    .EXAMPLE
    Get-ProxmoxNode | Get-ProxmoxNetworkInterface -Name vmbr0

    Shows vmbr0 on every node.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    [OutputType('PSProxmox.NetworkInterface')]
    param(
        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [SupportsWildcards()]
        [string] $Name,

        [ValidateSet('bridge', 'bond', 'eth', 'alias', 'vlan', 'fabric', 'OVSBridge', 'OVSBond', 'OVSPort', 'OVSIntPort', 'vnet', 'any_bridge', 'any_local_bridge')]
        [string] $Type
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection

        $query = @{}
        if ($Type) { $query.type = $Type }
        $interfaces = @(Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/nodes/$resolvedNode/network" -Query $query)

        foreach ($interface in $interfaces | Where-Object { $_ -and $_.iface } | Sort-Object iface) {
            if ($Name -and $interface.iface -notlike $Name) {
                continue
            }
            ConvertTo-ProxmoxNetworkInterface -InputObject $interface -Node $resolvedNode -Connection $resolvedConnection
        }
    }
}
