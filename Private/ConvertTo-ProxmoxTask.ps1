function ConvertTo-ProxmoxTask {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object] $Task,

        [Parameter(Mandatory)]
        [object] $Connection
    )

    # Task lists report 'status' as the exit status of finished tasks; the status endpoint reports
    # 'running' or 'stopped' plus a separate 'exitstatus'.
    $exitStatus = if ($Task.PSObject.Properties['exitstatus']) { $Task.exitstatus } elseif ($Task.status -ne 'running' -and $Task.status -ne 'stopped') { $Task.status } else { $null }
    $isRunning = $Task.status -eq 'running' -or (-not $Task.endtime -and -not $exitStatus)

    $status = if ($isRunning) { 'Running' }
    elseif ($exitStatus -eq 'OK') { 'OK' }
    elseif ($exitStatus -like 'WARNINGS*') { 'Warning' }
    else { 'Failed' }

    $startTime = if ($Task.starttime) { [DateTimeOffset]::FromUnixTimeSeconds([long] $Task.starttime).LocalDateTime } else { $null }
    $endTime = if ($Task.endtime) { [DateTimeOffset]::FromUnixTimeSeconds([long] $Task.endtime).LocalDateTime } else { $null }

    [pscustomobject][ordered]@{
        PSTypeName = 'PSProxmox.Task'
        UPID = $Task.upid
        Node = $Task.node
        Type = $Task.type
        VMId = if ("$($Task.id)" -match '^\d+$') { [int] $Task.id } else { $null }
        Id = $Task.id
        User = $Task.user
        Status = $status
        ExitStatus = $exitStatus
        StartTime = $startTime
        EndTime = $endTime
        Duration = if ($startTime -and $endTime) { $endTime - $startTime } else { $null }
        Connection = $Connection.Id
    }
}
