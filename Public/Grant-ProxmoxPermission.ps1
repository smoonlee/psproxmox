function Grant-ProxmoxPermission {
    <#
    .SYNOPSIS
    Grants Proxmox roles to users, API tokens, or groups.

    .DESCRIPTION
    Grants roles on a path. By default the roles also apply to everything below the path.

    .PARAMETER Principal
    Users (user@realm), API tokens (user@realm!name), or groups (names without @). The kind is detected from the name. Accepted from the pipeline by property name, including the TokenId property. Alias: TokenId.

    .PARAMETER Role
    Roles to grant, for example PVEVMAdmin. Accepted from the pipeline by property name.

    .PARAMETER Path
    Path the roles apply to, for example / for everything, /vms/101, or /storage/local. Defaults to /. Accepted from the pipeline by property name.

    .PARAMETER NoPropagate
    Apply the roles to the path only, not to everything below it.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Grant-ProxmoxPermission -Principal 'automation@pve!deploy' -Role PVEVMAdmin, PVEDatastoreUser -Path /

    Lets the deploy token manage VMs and use storage across the cluster.

    .EXAMPLE
    Grant-ProxmoxPermission -Principal helpdesk -Role PVEVMUser -Path /vms/101

    Lets the helpdesk group use VM 101.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipelineByPropertyName)]
        [Alias('TokenId')]
        [string[]] $Principal,

        [Parameter(Mandatory, Position = 1, ValueFromPipelineByPropertyName)]
        [string[]] $Role,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Path = '/',

        [switch] $NoPropagate,

        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $principals = Resolve-ProxmoxPrincipal -Principal $Principal

        $body = @{ path = $Path; roles = $Role -join ',' }
        foreach ($kind in 'users', 'tokens', 'groups') {
            if ($principals[$kind].Count) { $body[$kind] = $principals[$kind] -join ',' }
        }
        $body.propagate = -not $NoPropagate

        if ($PSCmdlet.ShouldProcess(($Principal -join ', '), "Grant role(s) $($Role -join ', ') on $Path")) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Put -Path '/access/acl' -Body $body | Out-Null
        }
    }
}