function Get-ProxmoxConnection {
    <#
    .SYNOPSIS
    Gets the Proxmox connections in the current session.

    .DESCRIPTION
    Lists connections created by Connect-ProxmoxServer, or returns one by name.

    .PARAMETER Name
    Name of the connection to return. Returns nothing if no connection has that name.

    .EXAMPLE
    Get-ProxmoxConnection

    Lists all connections.

    .EXAMPLE
    Get-ProxmoxConnection -Name lab

    Gets the connection named lab.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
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

    # Snapshot so callers can pipe into Disconnect-ProxmoxServer, which modifies the registry.
    @($script:ProxmoxConnections.Values)
}
