function Get-ProxmoxTask {
    <#
    .SYNOPSIS
    Gets Proxmox tasks.

    .DESCRIPTION
    Lists recent tasks on a node, newest first, or gets one task by its UPID. Tasks are the background jobs Proxmox runs for operations such as starting, backing up, or migrating a VM. Each task shows its type, VM ID, user, status (Running, OK, Warning, or Failed), and duration.

    .PARAMETER UPID
    ID of a task to get, for example the value returned by Start-ProxmoxVM. The node is taken from the UPID. Accepted from the pipeline by property name.

    .PARAMETER Node
    Node to list tasks on. Defaults to the connection's default node.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER VMId
    Only list tasks for this VM or container.

    .PARAMETER Type
    Only list tasks of this type, for example qmstart, vzdump, or qmigrate.

    .PARAMETER Failed
    Only list tasks that failed.

    .PARAMETER Running
    Only list tasks that are still running.

    .PARAMETER Since
    Only list tasks started at or after this time.

    .PARAMETER Limit
    Maximum number of tasks to return. Defaults to 50.

    .EXAMPLE
    Get-ProxmoxTask

    Lists the 50 most recent tasks on the default node.

    .EXAMPLE
    Get-ProxmoxTask -VMId 101 -Failed

    Lists failed tasks for VM 101.

    .EXAMPLE
    Get-ProxmoxTask -Running | Stop-ProxmoxTask

    Stops every running task on the default node.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(DefaultParameterSetName = 'List')]
    [OutputType('PSProxmox.Task')]
    param(
        [Parameter(ParameterSetName = 'UPID', Mandatory, ValueFromPipelineByPropertyName)]
        [string] $UPID,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [object] $Connection,

        [Parameter(ParameterSetName = 'List')]
        [int] $VMId,

        [Parameter(ParameterSetName = 'List')]
        [string] $Type,

        [Parameter(ParameterSetName = 'List')]
        [switch] $Failed,

        [Parameter(ParameterSetName = 'List')]
        [switch] $Running,

        [Parameter(ParameterSetName = 'List')]
        [datetime] $Since,

        [Parameter(ParameterSetName = 'List')]
        [ValidateRange(1, 10000)]
        [int] $Limit = 50
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection

        if ($PSCmdlet.ParameterSetName -eq 'UPID') {
            $resolvedNode = Resolve-ProxmoxTaskNode -UPID $UPID -Node $Node -Connection $resolvedConnection
            $status = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/nodes/$resolvedNode/tasks/$UPID/status"
            return ConvertTo-ProxmoxTask -Task $status -Connection $resolvedConnection
        }

        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        $query = @{ limit = $Limit }
        if ($PSBoundParameters.ContainsKey('VMId')) { $query.vmid = $VMId }
        if ($Type) { $query.typefilter = $Type }
        if ($Failed) { $query.errors = 1 }
        if ($Running) { $query.source = 'active' }
        if ($PSBoundParameters.ContainsKey('Since')) { $query.since = ([DateTimeOffset] $Since).ToUnixTimeSeconds() }

        foreach ($task in @(Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/nodes/$resolvedNode/tasks" -Query $query)) {
            ConvertTo-ProxmoxTask -Task $task -Connection $resolvedConnection
        }
    }
}