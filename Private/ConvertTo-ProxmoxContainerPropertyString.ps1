function ConvertTo-ProxmoxContainerPropertyString {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [System.Collections.IDictionary] $Options,

        # Key written as a bare leading value, such as the volume of a mount point.
        [string] $DefaultKey = 'volume'
    )

    $segments = [System.Collections.Generic.List[string]]::new()
    if ($Options.Contains($DefaultKey) -and "$($Options[$DefaultKey])") {
        $segments.Add([string] $Options[$DefaultKey])
    }
    foreach ($key in $Options.Keys) {
        if ($key -eq $DefaultKey -or $null -eq $Options[$key] -or "$($Options[$key])" -eq '') {
            continue
        }
        $segments.Add("$key=$($Options[$key])")
    }

    $segments -join ','
}
