function Wait-ProxmoxTask {
    <#
    .SYNOPSIS
    Waits for a Proxmox task to finish.

    .DESCRIPTION
    Polls a task until it stops. Returns the final status if the task succeeded or finished with warnings, and throws if it failed or did not finish within the timeout. The task keeps running on the server after a timeout.

    .PARAMETER UPID
    ID of the task to wait for. The node is taken from the UPID. Accepted from the pipeline by property name.

    .PARAMETER Node
    Node the task runs on. Defaults to the node in the UPID.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER TimeoutSeconds
    Maximum time to wait. Defaults to 600 seconds.

    .PARAMETER PollIntervalSeconds
    Time between status checks. Defaults to 2 seconds.

    .EXAMPLE
    $upid = Start-ProxmoxVM -VMId 101
    Wait-ProxmoxTask -UPID $upid

    Starts a VM and waits until it has started.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [string] $UPID,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [object] $Connection,

        [int] $TimeoutSeconds = 600,

        [int] $PollIntervalSeconds = 2
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxTaskNode -UPID $UPID -Node $Node -Connection $resolvedConnection
        Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $resolvedNode -UPID $UPID -TimeoutSeconds $TimeoutSeconds -PollIntervalSeconds $PollIntervalSeconds
    }
}