function New-ProxmoxFirewallRule {
    <#
    .SYNOPSIS
    Creates a Proxmox firewall rule.

    .DESCRIPTION
    Adds a rule to the firewall of the cluster, a node, a VM, a container, or a security group. Rules are enabled unless -Disabled is used. Proxmox adds new rules at the top (position 0), so they take priority over existing rules; use -Position to insert the rule further down. Use -SecurityGroup instead of -Direction and -Action to apply all rules of a security group. Like New-NetFirewallRule, but for traffic to and from Proxmox guests or hosts.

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

    .PARAMETER Direction
    Traffic direction the rule applies to: In (to the guest or host) or Out (from it). Required unless -SecurityGroup is used.

    .PARAMETER Action
    What to do with matching traffic: Accept, Drop (discard silently), or Reject (discard and tell the sender). Required unless -SecurityGroup is used.

    .PARAMETER SecurityGroup
    Name of a security group to apply. Creates a rule of type group that runs all rules in that group.

    .PARAMETER Macro
    Predefined Proxmox service macro, for example SSH, HTTP, HTTPS, DNS, or Ping. A macro sets protocol and ports for you.

    .PARAMETER Protocol
    IP protocol, for example tcp, udp, or icmp, or a protocol number.

    .PARAMETER Source
    Source address: an IP address, a network in CIDR notation, a range, a comma-separated list, an IP set (+name), or an alias.

    .PARAMETER Destination
    Destination address, in the same formats as -Source.

    .PARAMETER SourcePort
    Source port, port range (1024:65535), comma-separated list, or service name. Requires -Protocol tcp or udp.

    .PARAMETER DestinationPort
    Destination port, port range, comma-separated list, or service name. Requires -Protocol tcp or udp.

    .PARAMETER Log
    Log level for matching packets: emerg, alert, crit, err, warning, notice, info, debug, or nolog.

    .PARAMETER Interface
    Only match traffic on this interface. For VMs and containers use the adapter key, for example net0.

    .PARAMETER Comment
    Comment that describes the rule.

    .PARAMETER Disabled
    Create the rule disabled. Rules are enabled by default.

    .PARAMETER Position
    Position to insert the rule at. 0 (the default) is the top of the list. A position past the end adds the rule at the bottom.

    .PARAMETER PassThru
    Return the created rule.

    .EXAMPLE
    New-ProxmoxFirewallRule -VMId 101 -Direction In -Action Accept -Macro HTTPS -Comment 'Web traffic'

    Allows incoming HTTPS to VM 101.

    .EXAMPLE
    New-ProxmoxFirewallRule -Direction In -Action Accept -Protocol tcp -DestinationPort 22 -Source 10.0.0.0/24 -Position 2

    Adds a cluster rule allowing SSH from 10.0.0.0/24, inserted at position 2.

    .EXAMPLE
    Get-ProxmoxVM -Name web* | New-ProxmoxFirewallRule -SecurityGroup webservers

    Applies the webservers security group to every VM whose name starts with web.

    .EXAMPLE
    New-ProxmoxFirewallRule -Group webservers -Direction In -Action Accept -Macro HTTP

    Adds an HTTP rule to the webservers security group.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess, DefaultParameterSetName = 'Rule')]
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
        [object] $Connection,

        [Parameter(Mandatory, ParameterSetName = 'Rule')]
        [ValidateSet('In', 'Out')]
        [string] $Direction,

        [Parameter(Mandatory, ParameterSetName = 'Rule')]
        [ValidateSet('Accept', 'Drop', 'Reject')]
        [string] $Action,

        [Parameter(Mandatory, ParameterSetName = 'SecurityGroup')]
        [ValidatePattern('^[A-Za-z][A-Za-z0-9_-]+$')]
        [string] $SecurityGroup,

        [Parameter(ParameterSetName = 'Rule')]
        [ValidateNotNullOrEmpty()]
        [string] $Macro,

        [Parameter(ParameterSetName = 'Rule')]
        [ValidateNotNullOrEmpty()]
        [string] $Protocol,

        [Parameter(ParameterSetName = 'Rule')]
        [ValidateNotNullOrEmpty()]
        [string] $Source,

        [Parameter(ParameterSetName = 'Rule')]
        [ValidateNotNullOrEmpty()]
        [string] $Destination,

        [Parameter(ParameterSetName = 'Rule')]
        [ValidateNotNullOrEmpty()]
        [string] $SourcePort,

        [Parameter(ParameterSetName = 'Rule')]
        [ValidateNotNullOrEmpty()]
        [string] $DestinationPort,

        [Parameter(ParameterSetName = 'Rule')]
        [ValidateSet('emerg', 'alert', 'crit', 'err', 'warning', 'notice', 'info', 'debug', 'nolog')]
        [string] $Log,

        [ValidateNotNullOrEmpty()]
        [string] $Interface,

        [ValidateNotNullOrEmpty()]
        [string] $Comment,

        [switch] $Disabled,

        [ValidateRange(0, 100000)]
        [int] $Position,

        [switch] $PassThru
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $target = Resolve-ProxmoxFirewallPath -Scope $Scope -VMId $VMId -Node $Node -Group $Group -Connection $resolvedConnection

        $body = @{ enable = -not $Disabled }
        if ($PSCmdlet.ParameterSetName -eq 'SecurityGroup') {
            $body.type = 'group'
            $body.action = $SecurityGroup
        }
        else {
            $body.type = $Direction.ToLowerInvariant()
            $body.action = $Action.ToUpperInvariant()
            if ($PSBoundParameters.ContainsKey('Macro')) { $body.macro = $Macro }
            if ($PSBoundParameters.ContainsKey('Protocol')) { $body.proto = $Protocol }
            if ($PSBoundParameters.ContainsKey('Source')) { $body.source = $Source }
            if ($PSBoundParameters.ContainsKey('Destination')) { $body.dest = $Destination }
            if ($PSBoundParameters.ContainsKey('SourcePort')) { $body.sport = $SourcePort }
            if ($PSBoundParameters.ContainsKey('DestinationPort')) { $body.dport = $DestinationPort }
            if ($PSBoundParameters.ContainsKey('Log')) { $body.log = $Log }
        }
        if ($PSBoundParameters.ContainsKey('Interface')) { $body.iface = $Interface }
        if ($PSBoundParameters.ContainsKey('Comment')) { $body.comment = $Comment }

        $description = if ($body.type -eq 'group') { "security group $SecurityGroup" } else { "$Direction $Action" }
        if (-not $PSCmdlet.ShouldProcess($target.RulesPath, "Create firewall rule ($description)")) {
            return
        }

        # Proxmox always inserts new rules at position 0.
        Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path $target.RulesPath -Body $body | Out-Null

        if ($Position -gt 0) {
            # With the new rule at 0, the rule that was at $Position is now at $Position + 1; Proxmox inserts the moved
            # rule before the rule at 'moveto', so the new rule ends up at $Position.
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Put -Path "$($target.RulesPath)/0" -Body @{ moveto = $Position + 1 } | Out-Null
        }

        if ($PassThru) {
            $rules = @(Get-ProxmoxFirewallRule -Scope $target.Scope -VMId ([int] $target.VMId) -Node $target.Node -Group $target.Group -Connection $resolvedConnection)
            $expectedPosition = [math]::Min($Position, $rules.Count - 1)
            $rules | Where-Object Position -EQ $expectedPosition
        }
    }
}
