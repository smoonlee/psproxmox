function Stop-ProxmoxTask {
    <#
    .SYNOPSIS
    Stops a running Proxmox task.

    .DESCRIPTION
    Stops a task, for example a backup or migration that is taking too long.

    .PARAMETER UPID
    ID of the task to stop. The node is taken from the UPID. Accepted from the pipeline by property name.

    .PARAMETER Node
    Node the task runs on. Defaults to the node in the UPID.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Get-ProxmoxTask -Running -Type vzdump | Stop-ProxmoxTask

    Stops all running backups on the default node.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [string] $UPID,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxTaskNode -UPID $UPID -Node $Node -Connection $resolvedConnection
        if ($PSCmdlet.ShouldProcess($UPID, 'Stop Proxmox task')) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Delete -Path "/nodes/$resolvedNode/tasks/$UPID" | Out-Null
        }
    }
}