function ConvertFrom-ProxmoxSize {
    [CmdletBinding()]
    param(
        [AllowEmptyString()]
        [string] $Size
    )

    if ($Size -notmatch '^(\d+(?:\.\d+)?)([KMGT]?)$') {
        return $null
    }

    $multiplier = switch ($Matches[2]) {
        'K' { 1KB }
        'M' { 1MB }
        'G' { 1GB }
        'T' { 1TB }
        default { 1 }
    }

    [long] ([double] $Matches[1] * $multiplier)
}
