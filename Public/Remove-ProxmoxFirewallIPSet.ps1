function Remove-ProxmoxFirewallIPSet {
    <#
    .SYNOPSIS
    Deletes a Proxmox firewall IP set.

    .DESCRIPTION
    Deletes an IP set. Proxmox refuses to delete a set that still has entries unless -Force is used. Remove or change rules that refer to the set first. Asks for confirmation unless -Confirm:$false is used.

    .PARAMETER Name
    Name of the IP set to delete. Accepted from the pipeline by property name.

    .PARAMETER Scope
    Where the IP set lives: Cluster (usable by every firewall), VM, or Container. Nodes have no IP sets of their own. Defaults to VM when -VMId is given and to Cluster otherwise. Accepted from the pipeline by property name.

    .PARAMETER VMId
    ID of the VM or container whose firewall to use. Accepted from the pipeline by property name, so objects from Get-ProxmoxVM can be piped in. For containers, also pass -Scope Container.

    .PARAMETER Node
    Node the VM or container is on. Defaults to the connection's default node. Not used at cluster level. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Force
    Delete the IP set even if it still has entries.

    .EXAMPLE
    Remove-ProxmoxFirewallIPSet -Name old-office -Force

    Deletes the cluster IP set old-office and all its entries.

    .EXAMPLE
    Get-ProxmoxFirewallIPSet -VMId 101 | Where-Object EntryCount -eq 0 | Remove-ProxmoxFirewallIPSet

    Deletes the empty IP sets of VM 101.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipelineByPropertyName)]
        [ValidateNotNullOrEmpty()]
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

        [switch] $Force
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $target = Resolve-ProxmoxFirewallPath -Scope $Scope -VMId $VMId -Node $Node -Connection $resolvedConnection -AllowedScope Cluster, VM, Container
        $setPath = "$($target.Path)/ipset/$([uri]::EscapeDataString($Name))"

        $query = @{}
        if ($Force) { $query.force = 1 }

        if ($PSCmdlet.ShouldProcess($setPath, 'Delete firewall IP set')) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Delete -Path $setPath -Query $query | Out-Null
        }
    }
}
