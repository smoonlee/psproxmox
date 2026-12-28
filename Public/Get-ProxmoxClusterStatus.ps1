function Get-ProxmoxClusterStatus {
    <#
    .SYNOPSIS
    Gets the status of a Proxmox cluster.

    .DESCRIPTION
    Returns the cluster name, whether it is quorate (has enough nodes online to make changes), the number of nodes, the corosync configuration version, and the status of each node in Nodes: online, local (the node you are connected to), IP address, corosync node ID, and subscription level. For a standalone host without a cluster, Name and Version are empty, IsCluster is false, and Quorate is true.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Get-ProxmoxClusterStatus

    Shows whether the cluster is quorate and how many nodes it has.

    .EXAMPLE
    (Get-ProxmoxClusterStatus).Nodes | Where-Object { -not $_.Online }

    Lists the nodes that are offline.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    [OutputType('PSProxmox.ClusterStatus')]
    param(
        [object] $Connection
    )

    $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
    $entries = @(Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path '/cluster/status')

    $cluster = $entries | Where-Object type -EQ 'cluster' | Select-Object -First 1
    $nodes = foreach ($entry in $entries | Where-Object type -EQ 'node' | Sort-Object name) {
        [pscustomobject][ordered]@{
            PSTypeName = 'PSProxmox.ClusterNodeStatus'
            Name = $entry.name
            NodeId = if ($null -ne $entry.nodeid) { [int] $entry.nodeid } else { $null }
            Online = [bool] [int] $entry.online
            Local = [bool] [int] $entry.local
            IP = $entry.ip
            Level = if ($entry.level) { $entry.level } else { $null }
            Connection = $resolvedConnection.Id
        }
    }
    $nodes = @($nodes)

    # A standalone host has no cluster entry; it is always quorate on its own.
    [pscustomobject][ordered]@{
        PSTypeName = 'PSProxmox.ClusterStatus'
        Name = if ($cluster) { $cluster.name } else { $null }
        Quorate = if ($cluster) { [bool] [int] $cluster.quorate } else { $true }
        NodeCount = if ($cluster -and $null -ne $cluster.nodes) { [int] $cluster.nodes } else { $nodes.Count }
        OnlineNodeCount = @($nodes | Where-Object Online).Count
        Version = if ($cluster -and $null -ne $cluster.version) { [int] $cluster.version } else { $null }
        IsCluster = [bool] $cluster
        Nodes = $nodes
        Connection = $resolvedConnection.Id
    }
}
