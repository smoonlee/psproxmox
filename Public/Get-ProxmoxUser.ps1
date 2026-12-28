function Get-ProxmoxUser {
    <#
    .SYNOPSIS
    Lists Proxmox users.

    .DESCRIPTION
    Lists users with their realm, whether they are enabled, expiry, contact details, groups, and API tokens.

    .PARAMETER UserId
    User IDs to list, such as automation@pve. Supports wildcards.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Get-ProxmoxUser '*@pve'

    Lists users in the Proxmox VE realm.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    [OutputType('PSProxmox.User')]
    param(
        [Parameter(Position = 0)]
        [SupportsWildcards()]
        [string] $UserId,

        [object] $Connection
    )

    $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
    $users = @(Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path '/access/users' -Query @{ full = 1 })

    foreach ($user in $users | Sort-Object userid) {
        if ($UserId -and $user.userid -notlike $UserId) {
            continue
        }

        [pscustomobject][ordered]@{
            PSTypeName = 'PSProxmox.User'
            UserId = $user.userid
            Realm = ($user.userid -split '@', 2)[1]
            Enabled = "$($user.enable)" -ne '0'
            Expires = ConvertFrom-ProxmoxEpoch -Value $user.expire
            FirstName = $user.firstname
            LastName = $user.lastname
            Email = $user.email
            Groups = [string[]] @(@($user.groups) | ForEach-Object { "$_" -split ',' } | Where-Object { $_ })
            Tokens = [string[]] @(@($user.tokens) | Where-Object { $_ } | ForEach-Object { "$($user.userid)!$($_.tokenid)" })
            Comment = $user.comment
            Connection = $resolvedConnection.Id
        }
    }
}