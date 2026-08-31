function Get-ProxmoxNode {
    [CmdletBinding()]
    param(
        [object] $Connection,

        [string] $Name
    )

    $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
    $nodes = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path '/nodes'

    if ($Name) {
        $nodes | Where-Object node -EQ $Name
    }
    else {
        $nodes
    }
}
