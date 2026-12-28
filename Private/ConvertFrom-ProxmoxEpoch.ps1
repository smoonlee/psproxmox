function ConvertFrom-ProxmoxEpoch {
    [CmdletBinding()]
    param(
        [object] $Value
    )

    # Proxmox uses 0 or an empty value for "never".
    if ("$Value" -match '^\d+$' -and [long] $Value -gt 0) {
        [DateTimeOffset]::FromUnixTimeSeconds([long] $Value).LocalDateTime
    }
}