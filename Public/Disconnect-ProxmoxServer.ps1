function Disconnect-ProxmoxServer {
    <#
    .SYNOPSIS
    Removes a Proxmox connection from the session.

    .DESCRIPTION
    Removes a connection created by Connect-ProxmoxServer. If it was the default connection, another remaining connection becomes the default.

    .PARAMETER Connection
    Connection to remove: a connection object or its name. Defaults to the default connection. Accepts connection objects from the pipeline.

    .EXAMPLE
    Disconnect-ProxmoxServer -Connection lab

    Removes the connection named lab.

    .EXAMPLE
    Get-ProxmoxConnection | Disconnect-ProxmoxServer

    Removes all connections.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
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
