function Remove-ProxmoxFirewallIPSetEntry {
    <#
    .SYNOPSIS
    Removes addresses from a Proxmox firewall IP set.

    .DESCRIPTION
    Removes one or more entries from an IP set. The CIDR must match the entry exactly as Proxmox lists it, for example 10.0.0.5 rather than 10.0.0.5/32 if it was added without a prefix length.

    .PARAMETER Name
    Name of the IP set. Accepted from the pipeline by property name (also as IPSetName, so entries from Get-ProxmoxFirewallIPSet can be piped in).

    .PARAMETER CIDR
    Entries to remove. Accepted from the pipeline by property name.

    .PARAMETER Scope
    Where the IP set lives: Cluster (usable by every firewall), VM, or Container. Nodes have no IP sets of their own. Defaults to VM when -VMId is given and to Cluster otherwise. Accepted from the pipeline by property name.

    .PARAMETER VMId
    ID of the VM or container whose firewall to use. Accepted from the pipeline by property name, so objects from Get-ProxmoxVM can be piped in. For containers, also pass -Scope Container.

    .PARAMETER Node
    Node the VM or container is on. Defaults to the connection's default node. Not used at cluster level. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Remove-ProxmoxFirewallIPSetEntry -Name trusted -CIDR 192.168.1.10

    Removes 192.168.1.10 from the cluster IP set trusted.

    .EXAMPLE
    (Get-ProxmoxFirewallIPSet -Name trusted).Entries | Where-Object Comment -eq 'Temp' | Remove-ProxmoxFirewallIPSetEntry

    Removes every entry with the comment Temp from the trusted set.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipelineByPropertyName)]
        [Alias('IPSetName')]
        [ValidateNotNullOrEmpty()]
        [string] $Name,

        [Parameter(Mandatory, Position = 1, ValueFromPipelineByPropertyName)]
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
        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $target = Resolve-ProxmoxFirewallPath -Scope $Scope -VMId $VMId -Node $Node -Connection $resolvedConnection -AllowedScope Cluster, VM, Container
        $setPath = "$($target.Path)/ipset/$([uri]::EscapeDataString($Name))"

        foreach ($entry in $CIDR) {
            $entryPath = "$setPath/$([uri]::EscapeDataString($entry))"
            if ($PSCmdlet.ShouldProcess($entryPath, 'Remove firewall IP set entry')) {
                Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Delete -Path $entryPath | Out-Null
            }
        }
    }
}
