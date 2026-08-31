function Format-ProxmoxDisk {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Storage,

        [Parameter(Mandatory)]
        [int] $SizeGB,

        [ValidateSet('Raw', 'Qcow2', 'Vmdk')]
        [string] $Format,

        [switch] $SSD,

        [switch] $Discard
    )

    $parts = @("$Storage`:$SizeGB")
    if ($Format) { $parts += "format=$($Format.ToLowerInvariant())" }
    if ($SSD) { $parts += 'ssd=1' }
    if ($Discard) { $parts += 'discard=on' }

    $parts -join ','
}
