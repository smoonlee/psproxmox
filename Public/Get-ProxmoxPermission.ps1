function Get-ProxmoxPermission {
    <#
    .SYNOPSIS
    Lists Proxmox permissions.

    .DESCRIPTION
    Lists the access control entries that grant roles to users, API tokens, and groups on paths such as / or /vms/101.

    .PARAMETER Path
    Only list entries on this path, for example /vms/101.

    .PARAMETER Principal
    Only list entries for these users, tokens, or groups. Supports wildcards.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Get-ProxmoxPermission -Principal '*!*'

    Lists the permissions granted to API tokens.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    [OutputType('PSProxmox.Permission')]
    param(
        [string] $Path,

        [SupportsWildcards()]
        [string] $Principal,

        [object] $Connection
    )

    $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
    $typeNames = @{ user = 'User'; group = 'Group'; token = 'Token' }

    foreach ($entry in @(Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path '/access/acl') | Sort-Object path, ugid, roleid) {
        if ($Path -and $entry.path -ne $Path) { continue }
        if ($Principal -and $entry.ugid -notlike $Principal) { continue }

        [pscustomobject][ordered]@{
            PSTypeName = 'PSProxmox.Permission'
            Path = $entry.path
            Principal = $entry.ugid
            PrincipalType = $typeNames["$($entry.type)"]
            Role = $entry.roleid
            Propagate = "$($entry.propagate)" -ne '0'
            Connection = $resolvedConnection.Id
        }
    }
}