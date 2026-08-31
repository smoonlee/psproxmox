function Get-ProxmoxVM {
    [CmdletBinding(DefaultParameterSetName = 'List')]
    param(
        [Parameter(ParameterSetName = 'ById')]
        [int] $VMId,

        [string] $Node,

        [object] $Connection
    )

    $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection

    if ($PSCmdlet.ParameterSetName -eq 'ById') {
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        return Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/nodes/$resolvedNode/qemu/$VMId/config"
    }

    $query = @{ type = 'vm' }
    $resources = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path '/cluster/resources' -Query $query
    if ($Node) {
        $resources | Where-Object node -EQ $Node
    }
    else {
        $resources
    }
}
