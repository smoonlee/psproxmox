function Get-ProxmoxISO {
    [CmdletBinding()]
    param(
        [string] $Node,

        [object] $Connection,

        [string] $Storage = 'local',

        [string] $Name
    )

    $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
    $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
    $content = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/nodes/$resolvedNode/storage/$Storage/content" -Query @{ content = 'iso' }

    if ($Name) {
        $content | Where-Object { $_.volid -like "*$Name*" -or $_.name -like "*$Name*" }
    }
    else {
        $content
    }
}
