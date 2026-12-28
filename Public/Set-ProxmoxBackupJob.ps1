function Set-ProxmoxBackupJob {
    <#
    .SYNOPSIS
    Changes a scheduled Proxmox backup job.

    .DESCRIPTION
    Changes a backup job. Only the settings you specify change, except that any -Keep* setting replaces the job's retention rules as a whole.

    .PARAMETER Id
    ID of the job. Accepted from the pipeline by property name.

    .PARAMETER Enabled
    Enable ($true) or disable ($false) the job.

    .PARAMETER Schedule
    When the job runs, as a systemd calendar event: for example daily, sun 01:00, mon..fri 22:00, or *-*-* 02:30.

    .PARAMETER Storage
    Backup storage, for example local or a Proxmox Backup Server storage.

    .PARAMETER VMId
    Back up these guests instead of the current selection.

    .PARAMETER All
    Back up every guest instead of the current selection.

    .PARAMETER Mode
    Snapshot (default) backs up running guests live; Suspend pauses them briefly; Stop shuts them down for the backup.

    .PARAMETER Compression
    Zstd (default), Gzip, Lzo, or None.

    .PARAMETER Notes
    Notes for each backup. Proxmox replaces {{guestname}}, {{node}}, {{vmid}}, and {{cluster}}. Use an empty string to clear them.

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
    Comment for the job. Use an empty string to clear it.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or its name. Defaults to the default connection. Accepted from the pipeline by property name.

    .PARAMETER PassThru
    Return the updated job.

    .EXAMPLE
    Get-ProxmoxBackupJob | Set-ProxmoxBackupJob -Enabled $false

    Pauses all backup jobs.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('PSProxmox.BackupJob')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipelineByPropertyName)]
        [string] $Id,

        [bool] $Enabled,

        [string] $Schedule,

        [string] $Storage,

        [int[]] $VMId,

        [switch] $All,

        [ValidateSet('Snapshot', 'Suspend', 'Stop')]
        [string] $Mode,

        [ValidateSet('Zstd', 'Gzip', 'Lzo', 'None')]
        [string] $Compression,

        [AllowEmptyString()]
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
        [AllowEmptyString()]
        [string] $Comment,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [switch] $PassThru
    )

    process {
        if ($PSBoundParameters.ContainsKey('VMId') -and $All) {
            throw '-VMId and -All cannot be used together.'
        }

        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $body = @{}
        $delete = [System.Collections.Generic.List[string]]::new()

        if ($PSBoundParameters.ContainsKey('Enabled')) { $body.enabled = $Enabled }
        if ($Schedule) { $body.schedule = $Schedule }
        if ($Storage) { $body.storage = $Storage }
        if ($PSBoundParameters.ContainsKey('VMId')) {
            $body.vmid = $VMId -join ','
            $delete.Add('all')
        }
        if ($All) {
            $body.all = $true
            $delete.Add('vmid')
        }
        if ($Mode) { $body.mode = $Mode.ToLowerInvariant() }
        if ($Compression) { $body.compress = if ($Compression -eq 'None') { '0' } else { $Compression.ToLowerInvariant() } }
        if ($PSBoundParameters.ContainsKey('Notes')) {
            if ($Notes) { $body['notes-template'] = $Notes } else { $delete.Add('notes-template') }
        }
        if ($PSBoundParameters.ContainsKey('Comment')) {
            if ($Comment) { $body.comment = $Comment } else { $delete.Add('comment') }
        }
        # Retention settings replace the job's current retention as a whole.
        $retention = ConvertTo-ProxmoxPruneSetting -BoundParameters $PSBoundParameters
        if ($retention) { $body['prune-backups'] = $retention }
        if ($delete.Count) { $body.delete = $delete -join ',' }

        if ($body.Count -eq 0) {
            Write-Verbose "No settings were specified for backup job $Id; nothing to change."
        }
        elseif ($PSCmdlet.ShouldProcess($Id, "Set backup job ($(@($body.Keys | Sort-Object) -join ', '))")) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Put -Path "/cluster/backup/$([uri]::EscapeDataString($Id))" -Body $body | Out-Null
        }

        if ($PassThru) {
            Get-ProxmoxBackupJob -Id $Id -Connection $resolvedConnection
        }
    }
}