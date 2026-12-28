function ConvertTo-ProxmoxMegabyte {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [long] $Bytes,

        [Parameter(Mandatory)]
        [string] $ParameterName
    )

    if ($Bytes % 1MB -ne 0) {
        throw "-$ParameterName must be a whole number of megabytes, for example 512MB or 4GB."
    }

    [long] ($Bytes / 1MB)
}
