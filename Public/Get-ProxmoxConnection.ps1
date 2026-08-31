function Get-ProxmoxConnection {
    [CmdletBinding()]
    param(
        [string] $Name
    )

    if ($Name) {
        if ($script:ProxmoxConnections.ContainsKey($Name)) {
            return $script:ProxmoxConnections[$Name]
        }

        return
    }

    $script:ProxmoxConnections.Values
}
