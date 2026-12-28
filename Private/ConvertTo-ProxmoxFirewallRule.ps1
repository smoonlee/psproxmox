function ConvertTo-ProxmoxFirewallRule {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object] $Rule,

        [Parameter(Mandatory)]
        [object] $Target,

        [Parameter(Mandatory)]
        [object] $Connection
    )

    $direction = switch ("$($Rule.type)") {
        'in' { 'In' }
        'out' { 'Out' }
        'group' { 'Group' }
        'forward' { 'Forward' }
        default { "$($Rule.type)" }
    }

    [pscustomobject][ordered]@{
        PSTypeName = 'PSProxmox.FirewallRule'
        Position = [int] $Rule.pos
        Enabled = "$($Rule.enable)" -eq '1'
        Direction = $direction
        Action = $Rule.action
        Macro = $Rule.macro
        Protocol = $Rule.proto
        Source = $Rule.source
        Destination = $Rule.dest
        SourcePort = $Rule.sport
        DestinationPort = $Rule.dport
        IcmpType = $Rule.'icmp-type'
        Interface = $Rule.iface
        Log = $Rule.log
        Comment = $Rule.comment
        Scope = $Target.Scope
        VMId = $Target.VMId
        Node = $Target.Node
        Group = $Target.Group
        Connection = $Connection.Id
    }
}
