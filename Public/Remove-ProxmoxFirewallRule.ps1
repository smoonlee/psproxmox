function Remove-ProxmoxFirewallRule {
    <#
    .SYNOPSIS
    Deletes Proxmox firewall rules.

    .DESCRIPTION
    Deletes the rule at a position. Deleting a rule moves the rules below it up one position, so when several rules are piped in they are deleted from the bottom up and the positions you selected stay correct. Like Remove-NetFirewallRule.

    .PARAMETER Position
    Position of the rule to delete. Accepted from the pipeline by property name.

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
    Remove-ProxmoxFirewallRule -VMId 101 -Position 3

    Deletes rule 3 of VM 101.

    .EXAMPLE
    Get-ProxmoxFirewallRule -VMId 101 | Where-Object { -not $_.Enabled } | Remove-ProxmoxFirewallRule

    Deletes all disabled rules of VM 101.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(0, 100000)]
        [int] $Position,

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

    begin {
        $pending = [System.Collections.Generic.List[object]]::new()
        $seen = [System.Collections.Generic.HashSet[string]]::new()
    }

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $target = Resolve-ProxmoxFirewallPath -Scope $Scope -VMId $VMId -Node $Node -Group $Group -Connection $resolvedConnection
        if ($seen.Add("$($resolvedConnection.Id)|$($target.RulesPath)|$Position")) {
            $pending.Add([pscustomobject]@{ Connection = $resolvedConnection; RulesPath = $target.RulesPath; Position = $Position })
        }
    }

    end {
        # Deleting a rule shifts the rules after it up by one, so delete from the bottom up.
        foreach ($item in ($pending | Sort-Object -Property Position -Descending)) {
            $rulePath = "$($item.RulesPath)/$($item.Position)"
            if ($PSCmdlet.ShouldProcess($rulePath, 'Delete firewall rule')) {
                Invoke-ProxmoxApiRequest -Connection $item.Connection -Method Delete -Path $rulePath | Out-Null
            }
        }
    }
}
