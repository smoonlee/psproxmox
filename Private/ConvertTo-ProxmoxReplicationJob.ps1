function ConvertTo-ProxmoxReplicationJob {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object] $Job,

        [object] $Status,

        [Parameter(Mandatory)]
        [object] $Connection
    )

    $vmId = if ("$($Job.guest)" -ne '') { [int] $Job.guest } elseif ("$($Job.id)" -match '^(\d+)-') { [int] $Matches[1] } else { $null }

    [pscustomobject][ordered]@{
        PSTypeName = 'PSProxmox.ReplicationJob'
        Id = $Job.id
        VMId = $vmId
        JobNumber = if ("$($Job.jobnum)" -ne '') { [int] $Job.jobnum } else { $null }
        SourceNode = if ($Job.source) { $Job.source } elseif ($Status) { $Status.source } else { $null }
        TargetNode = $Job.target
        Schedule = if ($Job.schedule) { $Job.schedule } else { '*/15' }
        RateLimitMbps = if ("$($Job.rate)" -ne '') { [double] $Job.rate } else { $null }
        Enabled = "$($Job.disable)" -ne '1'
        Comment = $Job.comment
        RemovalPending = if ($Job.remove_job) { $Job.remove_job } else { $null }
        LastSync = if ($Status) { ConvertFrom-ProxmoxEpoch -Value $Status.last_sync } else { $null }
        LastTry = if ($Status) { ConvertFrom-ProxmoxEpoch -Value $Status.last_try } else { $null }
        NextSync = if ($Status) { ConvertFrom-ProxmoxEpoch -Value $Status.next_sync } else { $null }
        Duration = if ($Status -and "$($Status.duration)" -ne '') { [timespan]::FromSeconds([double] $Status.duration) } else { $null }
        FailCount = if ($Status -and "$($Status.fail_count)" -ne '') { [int] $Status.fail_count } else { $null }
        Error = if ($Status) { $Status.error } else { $null }
        Connection = $Connection.Id
    }
}
