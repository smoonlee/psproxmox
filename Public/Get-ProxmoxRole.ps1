function Get-ProxmoxRole {
    <#
    .SYNOPSIS
    Lists Proxmox roles and their privileges.

    .DESCRIPTION
    Lists roles, which bundle privileges such as VM.PowerMgmt or Datastore.Audit, and whether each is built in.

    .PARAMETER Name
    Role names to list. Supports wildcards.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    (Get-ProxmoxRole PVEVMAdmin).Privileges

    Lists the privileges of the PVEVMAdmin role.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    [OutputType('PSProxmox.Role')]
    param(
        [Parameter(Position = 0)]
        [SupportsWildcards()]
        [string] $Name,

        [object] $Connection
    )

    $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
    foreach ($role in @(Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path '/access/roles') | Sort-Object roleid) {
        if ($Name -and $role.roleid -notlike $Name) {
            continue
        }

        [pscustomobject][ordered]@{
            PSTypeName = 'PSProxmox.Role'
            Name = $role.roleid
            BuiltIn = "$($role.special)" -eq '1'
            Privileges = [string[]] @("$($role.privs)" -split ',' | Where-Object { $_ } | Sort-Object)
            Connection = $resolvedConnection.Id
        }
    }
}