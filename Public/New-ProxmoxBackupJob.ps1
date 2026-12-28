function New-ProxmoxBackupJob {
    <#
    .SYNOPSIS
    Creates a scheduled Proxmox backup job.

    .DESCRIPTION
    Creates a backup job that backs up chosen guests, all guests, or a pool on a schedule, and prunes old backups by the -Keep* rules. Requires the Sys.Modify privilege, which only the Administrator role includes.

    .PARAMETER Schedule
    When the job runs, as a systemd calendar event: for example daily, sun 01:00, mon..fri 22:00, or *-*-* 02:30.

    .PARAMETER Storage
    Backup storage, for example local or a Proxmox Backup Server storage.

    .PARAMETER VMId
    IDs of the VMs and containers to back up.

    .PARAMETER All
    Back up every guest.

    .PARAMETER ExcludeVMId
    With -All, guests to leave out.

    .PARAMETER Pool
    Back up the guests in this pool.

    .PARAMETER Node
    Only back up guests on this node.

    .PARAMETER Mode
    Snapshot (default) backs up running guests live; Suspend pauses them briefly; Stop shuts them down for the backup.

    .PARAMETER Compression
    Zstd (default), Gzip, Lzo, or None.

    .PARAMETER Notes
    Notes for each backup. Proxmox replaces {{guestname}}, {{node}}, {{vmid}}, and {{cluster}}.

    .PARAMETER KeepLast
    Keep this many of the newest backups.

    .PARAMETER KeepHourly
    Keep the newest backup of each of this many hours.

    .PARAMETER KeepDaily
    Keep the newest backup of each of this many days.

    .PARAMETER KeepWeekly
    Keep the newest backup of each of this many weeks.

    .PARAMETER KeepMonthly
    Keep the newest backup of each of this many months.

    .PARAMETER KeepYearly
    Keep the newest backup of each of this many years.

    .PARAMETER KeepAll
    Keep all backups; overrides the other -Keep* settings.

    .PARAMETER Comment
    Comment for the job.

    .PARAMETER Id
    ID for the job. Defaults to backup- followed by random characters.

    .PARAMETER Disabled
    Create the job disabled.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER PassThru
    Return the new job.

    .EXAMPLE
    New-ProxmoxBackupJob -Schedule '02:00' -Storage local -All -KeepDaily 7 -KeepWeekly 4 -PassThru

    Backs up every guest at 02:00, keeping a week of dailies and a month of weeklies.

    .EXAMPLE
    New-ProxmoxBackupJob -Schedule 'sun 01:00' -Storage nfs-backups -VMId 101, 102 -Mode Stop -KeepLast 3

    Backs up two VMs every Sunday with them shut down, keeping the last three backups.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess, DefaultParameterSetName = 'VMId')]
    [OutputType('PSProxmox.BackupJob')]
    param(
        [Parameter(Mandatory)]
        [string] $Schedule,

        [Parameter(Mandatory)]
        [string] $Storage,

        [Parameter(ParameterSetName = 'VMId', Mandatory)]
        [int[]] $VMId,

        [Parameter(ParameterSetName = 'All', Mandatory)]
        [switch] $All,

        [Parameter(ParameterSetName = 'All')]
        [int[]] $ExcludeVMId,

        [Parameter(ParameterSetName = 'Pool', Mandatory)]
        [string] $Pool,

        [string] $Node,

        [ValidateSet('Snapshot', 'Suspend', 'Stop')]
        [string] $Mode = 'Snapshot',

        [ValidateSet('Zstd', 'Gzip', 'Lzo', 'None')]
        [string] $Compression = 'Zstd',

        [string] $Notes,

        [ValidateRange(0, 100000)]
        [int] $KeepLast,

        [ValidateRange(0, 100000)]
        [int] $KeepHourly,

        [ValidateRange(0, 100000)]
        [int] $KeepDaily,

        [ValidateRange(0, 100000)]
        [int] $KeepWeekly,

        [ValidateRange(0, 100000)]
        [int] $KeepMonthly,

        [ValidateRange(0, 100000)]
        [int] $KeepYearly,

        [switch] $KeepAll,
        [string] $Comment,

        [ValidatePattern('^[A-Za-z][A-Za-z0-9_-]*$')]
        [string] $Id,

        [switch] $Disabled,

        [object] $Connection,

        [switch] $PassThru
    )

    $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
    $jobId = if ($Id) { $Id } else { 'backup-' + [guid]::NewGuid().ToString('N').Substring(0, 8) }

    $body = @{
        id = $jobId
        type = 'vzdump'
        schedule = $Schedule
        storage = $Storage
        mode = $Mode.ToLowerInvariant()
        compress = if ($Compression -eq 'None') { '0' } else { $Compression.ToLowerInvariant() }
        enabled = -not $Disabled
    }
    switch ($PSCmdlet.ParameterSetName) {
        'VMId' { $body.vmid = $VMId -join ',' }
        'All' {
            $body.all = $true
            if ($ExcludeVMId) { $body.exclude = $ExcludeVMId -join ',' }
        }
        'Pool' { $body.pool = $Pool }
    }
    if ($Node) { $body.node = $Node }
    if ($Notes) { $body['notes-template'] = $Notes }
    if ($Comment) { $body.comment = $Comment }
    $retention = ConvertTo-ProxmoxPruneSetting -BoundParameters $PSBoundParameters
    if ($retention) { $body['prune-backups'] = $retention }

    if ($PSCmdlet.ShouldProcess($jobId, "Create backup job ($Schedule to $Storage)")) {
        Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path '/cluster/backup' -Body $body | Out-Null
        if ($PassThru) {
            Get-ProxmoxBackupJob -Id $jobId -Connection $resolvedConnection
        }
    }
}