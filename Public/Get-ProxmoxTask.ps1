function Get-ProxmoxTask {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $UPID,

        [string] $Node,

        [object] $Connection
    )

    $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
    $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
    Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/nodes/$resolvedNode/tasks/$UPID/status"
}
