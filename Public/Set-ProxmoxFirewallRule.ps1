function Set-ProxmoxFirewallRule {
    <#
    .SYNOPSIS
    Changes a Proxmox firewall rule.

    .DESCRIPTION
    Changes the settings of the rule at a position, or moves it. Only the settings you specify change; pass an empty string to clear a setting such as -Comment or -Source. Pipe rules from Get-ProxmoxFirewallRule to change them. Like Set-NetFirewallRule.

    .PARAMETER Position
    Position of the rule to change. Accepted from the pipeline by property name.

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

    .PARAMETER Enabled
    Enable ($true) or disable ($false) the rule.

    .PARAMETER Action
    New action: Accept, Drop, or Reject.

    .PARAMETER Macro
    New service macro. An empty string removes it.

    .PARAMETER Protocol
    New IP protocol. An empty string removes it.

    .PARAMETER Source
    New source address. An empty string removes it.

    .PARAMETER Destination
    New destination address. An empty string removes it.

    .PARAMETER SourcePort
    New source port. An empty string removes it.

    .PARAMETER DestinationPort
    New destination port. An empty string removes it.

    .PARAMETER Interface
    New interface. An empty string removes it.

    .PARAMETER Log
    New log level. An empty string removes it, so the default (nolog) applies.

    .PARAMETER Comment
    New comment. An empty string removes it.

    .PARAMETER MoveTo
    Move the rule so it ends up at this position. Other rules shift to make room. Done after any other changes.

    .PARAMETER PassThru
    Return the changed rule.

    .EXAMPLE
    Set-ProxmoxFirewallRule -VMId 101 -Position 0 -Enabled $false

    Disables the top rule of VM 101.

    .EXAMPLE
    Get-ProxmoxFirewallRule | Where-Object Comment -eq 'temp' | Set-ProxmoxFirewallRule -Enabled $false

    Disables every cluster rule with the comment temp.

    .EXAMPLE
    Set-ProxmoxFirewallRule -Position 5 -MoveTo 0 -Comment 'Allow monitoring' -PassThru

    Moves cluster rule 5 to the top and changes its comment.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('PSProxmox.FirewallRule')]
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
        [object] $Connection,

        [bool] $Enabled,

        [ValidateSet('Accept', 'Drop', 'Reject')]
        [string] $Action,

        [AllowEmptyString()]
        [string] $Macro,

        [AllowEmptyString()]
        [string] $Protocol,

        [AllowEmptyString()]
        [string] $Source,

        [AllowEmptyString()]
        [string] $Destination,

        [AllowEmptyString()]
        [string] $SourcePort,

        [AllowEmptyString()]
        [string] $DestinationPort,

        [AllowEmptyString()]
        [string] $Interface,

        [AllowEmptyString()]
        [ValidateSet('', 'emerg', 'alert', 'crit', 'err', 'warning', 'notice', 'info', 'debug', 'nolog')]
        [string] $Log,

        [AllowEmptyString()]
        [string] $Comment,

        [ValidateRange(0, 100000)]
        [int] $MoveTo,

        [switch] $PassThru
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $target = Resolve-ProxmoxFirewallPath -Scope $Scope -VMId $VMId -Node $Node -Group $Group -Connection $resolvedConnection
        $rulePath = "$($target.RulesPath)/$Position"

        $body = @{}
        $delete = [System.Collections.Generic.List[string]]::new()
        if ($PSBoundParameters.ContainsKey('Enabled')) { $body.enable = $Enabled }
        if ($PSBoundParameters.ContainsKey('Action')) { $body.action = $Action.ToUpperInvariant() }
        $clearable = [ordered]@{
            Macro = 'macro'
            Protocol = 'proto'
            Source = 'source'
            Destination = 'dest'
            SourcePort = 'sport'
            DestinationPort = 'dport'
            Interface = 'iface'
            Log = 'log'
            Comment = 'comment'
        }
        foreach ($parameterName in $clearable.Keys) {
            if ($PSBoundParameters.ContainsKey($parameterName)) {
                $value = $PSBoundParameters[$parameterName]
                if ($value) { $body[$clearable[$parameterName]] = $value } else { $delete.Add($clearable[$parameterName]) }
            }
        }
        if ($delete.Count) { $body.delete = $delete -join ',' }

        $moving = $PSBoundParameters.ContainsKey('MoveTo') -and $MoveTo -ne $Position
        if ($body.Count -eq 0 -and -not $moving) {
            Write-Verbose "No settings were specified for firewall rule $Position; nothing to change."
        }
        elseif ($PSCmdlet.ShouldProcess($rulePath, 'Set firewall rule')) {
            if ($body.Count) {
                Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Put -Path $rulePath -Body $body | Out-Null
            }
            if ($moving) {
                # Proxmox ignores other settings when 'moveto' is given, so moving is a separate request. It inserts the
                # rule before the rule currently at 'moveto', so moving down needs one more to land on -MoveTo.
                $moveTarget = if ($MoveTo -gt $Position) { $MoveTo + 1 } else { $MoveTo }
                Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Put -Path $rulePath -Body @{ moveto = $moveTarget } | Out-Null
            }
        }

        if ($PassThru) {
            $rules = @(Get-ProxmoxFirewallRule -Scope $target.Scope -VMId ([int] $target.VMId) -Node $target.Node -Group $target.Group -Connection $resolvedConnection)
            $expectedPosition = if ($moving) { [math]::Min($MoveTo, $rules.Count - 1) } else { $Position }
            $rules | Where-Object Position -EQ $expectedPosition
        }
    }
}
