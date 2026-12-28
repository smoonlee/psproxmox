function Get-ProxmoxNode {
    <#
    .SYNOPSIS
    Gets the nodes in a Proxmox cluster.

    .DESCRIPTION
    Returns one object per node with its status, CPU usage, processor count, memory, and uptime, similar to Hyper-V's Get-VMHost. Node objects can be piped to Get-ProxmoxVM.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Name
    Name of the node to return. Supports wildcards.

    .EXAMPLE
    Get-ProxmoxNode

    Lists all nodes.

    .EXAMPLE
    Get-ProxmoxNode -Name pve01 | Get-ProxmoxVM

    Lists the VMs on node pve01.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    [OutputType('PSProxmox.Node')]
    param(
        [object] $Connection,

        [SupportsWildcards()]
        [string] $Name
    )

    $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
    $nodes = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path '/nodes'

    foreach ($node in @($nodes) | Sort-Object node) {
        if ($Name -and $node.node -notlike $Name) {
            continue
        }

        $status = [string] $node.status
        $result = [pscustomobject][ordered]@{
            PSTypeName = 'PSProxmox.Node'
            Name = $node.node
            Status = if ($status) { $status.Substring(0, 1).ToUpperInvariant() + $status.Substring(1) } else { 'Unknown' }
            CPUUsage = [int] [math]::Round([double] $node.cpu * 100, [MidpointRounding]::AwayFromZero)
            LogicalProcessorCount = [int] $node.maxcpu
            MemoryCapacity = [long] $node.maxmem
            MemoryUsed = [long] $node.mem
            Uptime = [timespan]::FromSeconds([double] $node.uptime)
            Connection = $resolvedConnection.Id
        }
        # Lets nodes be piped to commands that take -Node, such as Get-ProxmoxVM.
        $result | Add-Member -MemberType AliasProperty -Name Node -Value Name
        $result
    }
}
