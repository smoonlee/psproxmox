function New-ProxmoxFirewallIPSet {
    <#
    .SYNOPSIS
    Creates a Proxmox firewall IP set.

    .DESCRIPTION
    Creates an empty IP set. Add addresses with Add-ProxmoxFirewallIPSetEntry and refer to the set in rules as +name.

    .PARAMETER Name
    Name of the IP set: 2 to 64 letters, digits, hyphens, or underscores, starting with a letter.

    .PARAMETER Scope
    Where the IP set lives: Cluster (usable by every firewall), VM, or Container. Nodes have no IP sets of their own. Defaults to VM when -VMId is given and to Cluster otherwise. Accepted from the pipeline by property name.

    .PARAMETER VMId
    ID of the VM or container whose firewall to use. Accepted from the pipeline by property name, so objects from Get-ProxmoxVM can be piped in. For containers, also pass -Scope Container.

    .PARAMETER Node
    Node the VM or container is on. Defaults to the connection's default node. Not used at cluster level. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Comment
    Comment that describes the IP set.

    .PARAMETER PassThru
    Return the created IP set.

    .EXAMPLE
    New-ProxmoxFirewallIPSet -Name trusted -Comment 'Admin networks'
    Add-ProxmoxFirewallIPSetEntry -Name trusted -CIDR 10.0.0.0/24

    Creates a cluster IP set and adds a network to it.

    .EXAMPLE
    New-ProxmoxFirewallIPSet -Name allowed -VMId 101

    Creates an IP set for VM 101.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('PSProxmox.FirewallIPSet')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [ValidateLength(2, 64)]
        [ValidatePattern('^[A-Za-z][A-Za-z0-9_-]+$')]
        [string] $Name,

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

        [switch] $PassThru
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $target = Resolve-ProxmoxFirewallPath -Scope $Scope -VMId $VMId -Node $Node -Connection $resolvedConnection -AllowedScope Cluster, VM, Container

        $body = @{ name = $Name }
        if ($PSBoundParameters.ContainsKey('Comment')) { $body.comment = $Comment }

        if ($PSCmdlet.ShouldProcess("$($target.Path)/ipset/$Name", 'Create firewall IP set')) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path "$($target.Path)/ipset" -Body $body | Out-Null
            if ($PassThru) {
                Get-ProxmoxFirewallIPSet -Name $Name -Scope $target.Scope -VMId ([int] $target.VMId) -Node $target.Node -Connection $resolvedConnection
            }
        }
    }
}
