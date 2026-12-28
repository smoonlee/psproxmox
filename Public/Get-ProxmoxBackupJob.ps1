function Get-ProxmoxBackupJob {
    <#
    .SYNOPSIS
    Lists scheduled Proxmox backup jobs.

    .DESCRIPTION
    Lists the cluster's scheduled backup jobs with their schedule, next run, storage, which guests they back up, and their retention settings.

    .PARAMETER Id
    Job IDs to list. Supports wildcards.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Get-ProxmoxBackupJob | Where-Object Enabled

    Lists the enabled backup jobs.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    [OutputType('PSProxmox.BackupJob')]
    param(
        [Parameter(Position = 0)]
        [SupportsWildcards()]
        [string] $Id,

        [object] $Connection
    )

    $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
    foreach ($job in @(Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path '/cluster/backup') | Where-Object { $_ } | Sort-Object id) {
        if ($Id -and $job.id -notlike $Id) {
            continue
        }
        ConvertTo-ProxmoxBackupJob -Job $job -Connection $resolvedConnection
    }
}