function Get-ProxmoxFirewallRule {
    <#
    .SYNOPSIS
    Gets Proxmox firewall rules.

    .DESCRIPTION
    Lists the firewall rules of the cluster, a node, a VM, a container, or a security group, ordered by position. Proxmox checks rules from the top (position 0) down and uses the first rule that matches. Each rule shows its direction (In, Out, or Group for a rule that applies a security group), action (ACCEPT, DROP, REJECT, or the security group name), macro, protocol, addresses, ports, interface, log level, and comment. This is the Proxmox counterpart of Get-NetFirewallRule; Hyper-V itself has no per-VM firewall, Proxmox filters traffic on the host for each VM network adapter.

    .PARAMETER Scope
    Firewall level to work on: Cluster (datacenter-wide rules), Node (rules for the Proxmox host itself), VM, or Container. Defaults to VM when -VMId is given and to Cluster otherwise. Accepted from the pipeline by property name.

    .PARAMETER VMId
    ID of the VM or container whose firewall to use. Accepted from the pipeline by property name, so objects from Get-ProxmoxVM can be piped in. For containers, also pass -Scope Container.

    .PARAMETER Node
    Node the VM or container is on, or the node whose host firewall to use. Defaults to the connection's default node. Not used at cluster level. Accepted from the pipeline by property name.

    .PARAMETER Group
    Name of a security group to work on instead of a cluster, node, VM, or container rule list. Security groups are defined at cluster level. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Get-ProxmoxFirewallRule

    Lists the datacenter-wide (cluster) firewall rules.

    .EXAMPLE
    Get-ProxmoxVM -Name web01 | Get-ProxmoxFirewallRule

    Lists the firewall rules of VM web01.

    .EXAMPLE
    Get-ProxmoxFirewallRule -Scope Container -VMId 200

    Lists the firewall rules of container 200.

    .EXAMPLE
    Get-ProxmoxFirewallRule -Group webservers

    Lists the rules in the webservers security group.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    [OutputType('PSProxmox.FirewallRule')]
    param(
        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateSet('Cluster', 'Node', 'VM', 'Container')]
        [string] $Scope,

        [Parameter(ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Group,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $target = Resolve-ProxmoxFirewallPath -Scope $Scope -VMId $VMId -Node $Node -Group $Group -Connection $resolvedConnection

        Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path $target.RulesPath |
            ForEach-Object { ConvertTo-ProxmoxFirewallRule -Rule $_ -Target $target -Connection $resolvedConnection } |
            Sort-Object Position
    }
}
