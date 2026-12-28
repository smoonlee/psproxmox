function ConvertTo-ProxmoxPruneSetting {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [System.Collections.IDictionary] $BoundParameters
    )

    # Builds Proxmox's 'prune-backups' value, such as 'keep-last=3,keep-daily=7', from -Keep* parameters.
    $map = [ordered]@{ KeepLast = 'keep-last'; KeepHourly = 'keep-hourly'; KeepDaily = 'keep-daily'; KeepWeekly = 'keep-weekly'; KeepMonthly = 'keep-monthly'; KeepYearly = 'keep-yearly' }
    $parts = foreach ($parameterName in $map.Keys) {
        if ($BoundParameters.ContainsKey($parameterName)) { "$($map[$parameterName])=$($BoundParameters[$parameterName])" }
    }
    if ($BoundParameters.ContainsKey('KeepAll') -and $BoundParameters['KeepAll']) {
        $parts = @('keep-all=1')
    }
    if ($parts) { $parts -join ',' } else { $null }
}