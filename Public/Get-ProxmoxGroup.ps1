function Get-ProxmoxGroup {
    <#
    .SYNOPSIS
    Lists Proxmox groups.

    .DESCRIPTION
    Lists user groups with their members and comments.

    .PARAMETER Name
    Group names to list. Supports wildcards.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Get-ProxmoxGroup

    Lists all groups and their members.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    [OutputType('PSProxmox.Group')]
    param(
        [Parameter(Position = 0)]
        [SupportsWildcards()]
        [string] $Name,

        [object] $Connection
    )

    $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
    foreach ($group in @(Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path '/access/groups') | Sort-Object groupid) {
        if ($Name -and $group.groupid -notlike $Name) {
            continue
        }

        [pscustomobject][ordered]@{
            PSTypeName = 'PSProxmox.Group'
            Name = $group.groupid
            Members = [string[]] @("$($group.users)" -split ',' | Where-Object { $_ } | Sort-Object)
            Comment = $group.comment
            Connection = $resolvedConnection.Id
        }
    }
}