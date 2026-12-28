function ConvertTo-ProxmoxHAResource {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object] $Resource,

        [Parameter(Mandatory)]
        [object] $Connection
    )

    $sid = "$($Resource.sid)"
    $type = "$($Resource.type)"
    $vmId = $null
    if ($sid -match '^(?:(vm|ct):)?(\d+)$') {
        if (-not $type) { $type = $Matches[1] }
        $vmId = [int] $Matches[2]
    }

    [pscustomobject][ordered]@{
        PSTypeName = 'PSProxmox.HAResource'
        Sid = $sid
        GuestType = switch ($type) { 'vm' { 'VM' } 'ct' { 'Container' } default { $type } }
        VMId = $vmId
        State = if ($Resource.state) { "$($Resource.state)" } else { 'started' }
        MaxRestart = if ("$($Resource.max_restart)" -ne '') { [int] $Resource.max_restart } else { 1 }
        MaxRelocate = if ("$($Resource.max_relocate)" -ne '') { [int] $Resource.max_relocate } else { 1 }
        Failback = if ("$($Resource.failback)" -ne '') { "$($Resource.failback)" -eq '1' } else { $null }
        AutoRebalance = if ("$($Resource.'auto-rebalance')" -ne '') { "$($Resource.'auto-rebalance')" -eq '1' } else { $null }
        Comment = $Resource.comment
        Connection = $Connection.Id
    }
}
