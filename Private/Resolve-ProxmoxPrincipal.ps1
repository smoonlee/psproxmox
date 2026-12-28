function Resolve-ProxmoxPrincipal {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string[]] $Principal
    )

    # API tokens look like user@realm!name, users like user@realm, and anything else is a group.
    $result = @{ users = [System.Collections.Generic.List[string]]::new(); tokens = [System.Collections.Generic.List[string]]::new(); groups = [System.Collections.Generic.List[string]]::new() }
    foreach ($name in $Principal) {
        if ($name -match '^[^@!]+@[^@!]+![^@!]+$') { $result.tokens.Add($name) }
        elseif ($name -match '^[^@!]+@[^@!]+$') { $result.users.Add($name) }
        elseif ($name -notmatch '[@!]') { $result.groups.Add($name) }
        else { throw "'$name' isn't a user (user@realm), API token (user@realm!token), or group name." }
    }
    $result
}