function Wait-ProxmoxTask {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [string] $UPID,

        [string] $Node,

        [object] $Connection,

        [int] $TimeoutSeconds = 600,

        [int] $PollIntervalSeconds = 2
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $resolvedNode -UPID $UPID -TimeoutSeconds $TimeoutSeconds -PollIntervalSeconds $PollIntervalSeconds
    }
}
