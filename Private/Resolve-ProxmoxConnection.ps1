function Resolve-ProxmoxConnection {
    [CmdletBinding()]
    param(
        [Parameter(ValueFromPipeline)]
        [object] $Connection
    )

    process {
        if ($Connection) {
            if ($Connection.PSTypeNames -contains 'PSProxmox.Connection') {
                return $Connection
            }

            if ($Connection -is [string] -and $script:ProxmoxConnections.ContainsKey($Connection)) {
                return $script:ProxmoxConnections[$Connection]
            }

            throw "Connection '$Connection' was not found. Use Connect-ProxmoxServer first."
        }

        if ($script:DefaultProxmoxConnectionId -and $script:ProxmoxConnections.ContainsKey($script:DefaultProxmoxConnectionId)) {
            return $script:ProxmoxConnections[$script:DefaultProxmoxConnectionId]
        }

        if ($script:ProxmoxConnections.Count -eq 1) {
            return @($script:ProxmoxConnections.Values)[0]
        }

        throw 'No default Proxmox connection is available. Pass -Connection or run Connect-ProxmoxServer.'
    }
}
