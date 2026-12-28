function Add-ProxmoxFirewallIPSetEntry {
    <#
    .SYNOPSIS
    Adds addresses to a Proxmox firewall IP set.

    .DESCRIPTION
    Adds one or more IP addresses or networks to an IP set.

    .PARAMETER Name
    Name of the IP set. Accepted from the pipeline by property name, so IP sets from Get-ProxmoxFirewallIPSet can be piped in.

    .PARAMETER CIDR
    IP addresses or networks to add, for example 10.0.0.5 or 10.0.0.0/24. An alias name also works.

    .PARAMETER Scope
    Where the IP set lives: Cluster (usable by every firewall), VM, or Container. Nodes have no IP sets of their own. Defaults to VM when -VMId is given and to Cluster otherwise. Accepted from the pipeline by property name.

    .PARAMETER VMId
    ID of the VM or container whose firewall to use. Accepted from the pipeline by property name, so objects from Get-ProxmoxVM can be piped in. For containers, also pass -Scope Container.

    .PARAMETER Node
    Node the VM or container is on. Defaults to the connection's default node. Not used at cluster level. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Comment
    Comment for the new entries.

    .PARAMETER NoMatch
    Add the entries as exceptions: addresses that match them are treated as not in the set.

    .EXAMPLE
    Add-ProxmoxFirewallIPSetEntry -Name trusted -CIDR 10.0.0.0/24, 192.168.1.10 -Comment 'Office'

    Adds a network and an address to the cluster IP set trusted.

    .EXAMPLE
    Add-ProxmoxFirewallIPSetEntry -Name trusted -CIDR 10.0.0.66 -NoMatch

    Excludes 10.0.0.66 from the trusted set even though 10.0.0.0/24 is in it.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipelineByPropertyName)]
        [Alias('IPSetName')]
        [ValidateNotNullOrEmpty()]
        [string] $Name,

        [Parameter(Mandatory, Position = 1)]
        [ValidateNotNullOrEmpty()]
        [string[]] $CIDR,

        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateSet('Cluster', 'VM', 'Container')]
        [string] $Scope,

        [Parameter(ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [ValidateNotNullOrEmpty()]
        [string] $Comment,

        [switch] $NoMatch
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $target = Resolve-ProxmoxFirewallPath -Scope $Scope -VMId $VMId -Node $Node -Connection $resolvedConnection -AllowedScope Cluster, VM, Container
        $setPath = "$($target.Path)/ipset/$([uri]::EscapeDataString($Name))"

        foreach ($entry in $CIDR) {
            $body = @{ cidr = $entry }
            if ($PSBoundParameters.ContainsKey('Comment')) { $body.comment = $Comment }
            if ($NoMatch) { $body.nomatch = $true }

            if ($PSCmdlet.ShouldProcess($setPath, "Add $entry to firewall IP set")) {
                Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path $setPath -Body $body | Out-Null
            }
        }
    }
}
