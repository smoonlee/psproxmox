function Add-ProxmoxVMConfigParameters {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [hashtable] $Body,

        [hashtable] $Parameters
    )

    foreach ($name in $Parameters.Keys) {
        $value = $Parameters[$name]
        if ($null -ne $value -and $value -ne '') {
            $Body[$name] = $value
        }
    }
}
