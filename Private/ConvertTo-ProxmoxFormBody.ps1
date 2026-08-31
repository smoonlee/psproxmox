function ConvertTo-ProxmoxFormBody {
    [CmdletBinding()]
    param(
        [hashtable] $Body
    )

    if (-not $Body) {
        return $null
    }

    $result = @{}
    foreach ($key in $Body.Keys) {
        $value = $Body[$key]
        if ($null -eq $value) {
            continue
        }

        if ($value -is [switch] -or $value -is [bool]) {
            $result[$key] = if ($value) { 1 } else { 0 }
            continue
        }

        if ($value -is [array]) {
            $result[$key] = ($value -join ',')
            continue
        }

        $result[$key] = $value
    }

    $result
}
