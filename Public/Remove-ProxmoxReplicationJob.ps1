function Remove-ProxmoxReplicationJob {
    <#
    .SYNOPSIS
    Deletes a Proxmox storage replication job.

    .DESCRIPTION
    Marks a replication job for removal. Proxmox then removes the replicated volumes from the target node and the replication snapshots from the source, unless -KeepVolumes is used.

    .PARAMETER Id
    ID of the job, for example 101-0. Accepted from the pipeline by property name.

    .PARAMETER Force
    Remove the job configuration immediately without cleaning up replicated volumes or snapshots. Use when the target node is gone. This does not skip confirmation.

    .PARAMETER KeepVolumes
    Keep the replicated data on the target node.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Remove-ProxmoxReplicationJob -Id 101-0

    Deletes job 101-0 and its replicated data after confirmation.

    .EXAMPLE
    Get-ProxmoxReplicationJob -VMId 101 | Remove-ProxmoxReplicationJob -KeepVolumes -Confirm:$false

    Deletes all replication jobs of VM 101 but keeps the copies on the target nodes.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipelineByPropertyName)]
        [ValidatePattern('^\d+-\d+$', ErrorMessage = "'{0}' isn't a replication job ID such as 101-0.")]
        [string] $Id,

        [switch] $Force,

        [switch] $KeepVolumes,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection

        $query = @{}
        if ($Force) { $query.force = 1 }
        if ($KeepVolumes) { $query.keep = 1 }

        if ($PSCmdlet.ShouldProcess($Id, 'Delete replication job')) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Delete -Path "/cluster/replication/$Id" -Query $query | Out-Null
        }
    }
}
