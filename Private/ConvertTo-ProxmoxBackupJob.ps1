function ConvertTo-ProxmoxBackupJob {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object] $Job,

        [Parameter(Mandatory)]
        [object] $Connection
    )

    $retention = @{}
    foreach ($part in "$($Job.'prune-backups')" -split ',' | Where-Object { $_ }) {
        $key, $value = $part -split '=', 2
        $retention[$key] = [int] $value
    }

    $compressionNames = @{ zstd = 'Zstd'; gzip = 'Gzip'; lzo = 'Lzo'; '0' = 'None' }

    [pscustomobject][ordered]@{
        PSTypeName = 'PSProxmox.BackupJob'
        Id = $Job.id
        Enabled = "$($Job.enabled)" -ne '0'
        Schedule = $Job.schedule
        NextRun = ConvertFrom-ProxmoxEpoch -Value $Job.'next-run'
        Storage = $Job.storage
        AllGuests = "$($Job.all)" -eq '1'
        VMIds = [int[]] @("$($Job.vmid)" -split ',' | Where-Object { $_ -match '^\d+$' })
        ExcludeVMIds = [int[]] @("$($Job.exclude)" -split ',' | Where-Object { $_ -match '^\d+$' })
        Pool = $Job.pool
        Node = $Job.node
        Mode = if ($Job.mode) { (Get-Culture).TextInfo.ToTitleCase([string] $Job.mode) } else { 'Snapshot' }
        Compression = if ($null -ne $Job.compress -and $compressionNames.ContainsKey([string] $Job.compress)) { $compressionNames[[string] $Job.compress] } else { $Job.compress }
        Notes = $Job.'notes-template'
        KeepLast = $retention['keep-last']
        KeepHourly = $retention['keep-hourly']
        KeepDaily = $retention['keep-daily']
        KeepWeekly = $retention['keep-weekly']
        KeepMonthly = $retention['keep-monthly']
        KeepYearly = $retention['keep-yearly']
        KeepAll = $retention['keep-all'] -eq 1
        Comment = $Job.comment
        Connection = $Connection.Id
    }
}