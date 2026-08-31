function Disconnect-ProxmoxServer {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(ValueFromPipeline)]
        [object] $Connection
    )

    process {
        $resolved = Resolve-ProxmoxConnection -Connection $Connection
        if ($PSCmdlet.ShouldProcess($resolved.Id, 'Disconnect Proxmox server')) {
            $script:ProxmoxConnections.Remove($resolved.Id)
            if ($script:DefaultProxmoxConnectionId -eq $resolved.Id) {
                $script:DefaultProxmoxConnectionId = if ($script:ProxmoxConnections.Count) { @($script:ProxmoxConnections.Keys)[0] } else { $null }
            }
        }
    }
}
