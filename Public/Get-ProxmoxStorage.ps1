function Get-ProxmoxStorage {
    [CmdletBinding()]
    param(
        [string] $Node,

        [object] $Connection,

        [string] $Name,

        [string] $Content
    )

    $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
    $query = @{}
    if ($Content) { $query.content = $Content }

    if ($Node) {
        $storage = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/nodes/$Node/storage" -Query $query
    }
    else {
        $storage = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path '/storage'
    }

    if ($Name) {
        $storage | Where-Object { $_.storage -eq $Name -or $_.Name -eq $Name }
    }
    else {
        $storage
    }
}
