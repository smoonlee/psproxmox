function Get-ProxmoxReplicationJob {
    <#
    .SYNOPSIS
    Gets Proxmox storage replication jobs.

    .DESCRIPTION
    Lists storage replication jobs, which copy a guest's ZFS disks to another node on a schedule, similar to Hyper-V Replica between hosts. With -IncludeStatus, the last and next sync times, duration, failure count, and last error are read from every online node.

    .PARAMETER VMId
    Only return jobs for this guest. Accepted from the pipeline by property name.

    .PARAMETER Id
    Only return this job, for example 101-0.

    .PARAMETER IncludeStatus
    Also read sync status (LastSync, NextSync, LastTry, Duration, FailCount, Error) from the nodes. Makes one extra request per online node.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Get-ProxmoxReplicationJob

    Lists all replication jobs.

    .EXAMPLE
    Get-ProxmoxReplicationJob -IncludeStatus | Where-Object FailCount -GT 0

    Lists jobs whose last runs failed.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    [OutputType('PSProxmox.ReplicationJob')]
    param(
        [Parameter(ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [ValidatePattern('^\d+-\d+$', ErrorMessage = "'{0}' isn't a replication job ID such as 101-0.")]
        [string] $Id,

        [switch] $IncludeStatus,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection

        $jobs = @(Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path '/cluster/replication')
        if ($PSBoundParameters.ContainsKey('VMId')) { $jobs = @($jobs | Where-Object { "$($_.guest)" -eq "$VMId" }) }
        if ($Id) { $jobs = @($jobs | Where-Object { $_.id -eq $Id }) }

        $statusById = @{}
        if ($IncludeStatus -and $jobs.Count) {
            # Sync state is only kept on the node that currently runs the guest, so ask every online node.
            $nodes = @(Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path '/nodes' |
                    Where-Object { "$($_.status)" -ne 'offline' } |
                    ForEach-Object node)
            foreach ($nodeName in $nodes) {
                foreach ($status in @(Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/nodes/$nodeName/replication")) {
                    if ($status.id) { $statusById[$status.id] = $status }
                }
            }
        }

        $jobs |
            Sort-Object { [int] $_.guest }, { [int] $_.jobnum } |
            ForEach-Object { ConvertTo-ProxmoxReplicationJob -Job $_ -Status $statusById[$_.id] -Connection $resolvedConnection }
    }
}
