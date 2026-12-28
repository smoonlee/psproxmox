function Revoke-ProxmoxPermission {
    <#
    .SYNOPSIS
    Revokes Proxmox roles from users, API tokens, or groups.

    .DESCRIPTION
    Removes the access control entries that grant roles on a path.

    .PARAMETER Principal
    Users (user@realm), API tokens (user@realm!name), or groups (names without @). The kind is detected from the name. Accepted from the pipeline by property name, including the TokenId property. Alias: TokenId.

    .PARAMETER Role
    Roles to grant, for example PVEVMAdmin. Accepted from the pipeline by property name.

    .PARAMETER Path
    Path the roles apply to, for example / for everything, /vms/101, or /storage/local. Defaults to /. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Get-ProxmoxPermission -Principal 'automation@pve!deploy' | Revoke-ProxmoxPermission

    Revokes everything granted to the deploy token.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipelineByPropertyName)]
        [Alias('TokenId')]
        [string[]] $Principal,

        [Parameter(Mandatory, Position = 1, ValueFromPipelineByPropertyName)]
        [string[]] $Role,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Path = '/',

        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $principals = Resolve-ProxmoxPrincipal -Principal $Principal

        $body = @{ path = $Path; roles = $Role -join ',' }
        foreach ($kind in 'users', 'tokens', 'groups') {
            if ($principals[$kind].Count) { $body[$kind] = $principals[$kind] -join ',' }
        }
        $body.delete = $true

        if ($PSCmdlet.ShouldProcess(($Principal -join ', '), "Revoke role(s) $($Role -join ', ') on $Path")) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Put -Path '/access/acl' -Body $body | Out-Null
        }
    }
}