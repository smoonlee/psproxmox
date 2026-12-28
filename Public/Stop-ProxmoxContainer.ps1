function Stop-ProxmoxContainer {
    <#
    .SYNOPSIS
    Stops a Proxmox LXC container.

    .DESCRIPTION
    Stops a container immediately, or with -Shutdown asks it to shut down cleanly.

    .PARAMETER VMId
    ID of the container. Accepted from the pipeline by property name, so objects from Get-ProxmoxContainer can be piped in.

    .PARAMETER Node
    Proxmox node the container is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Shutdown
    Shut the container down cleanly instead of stopping it immediately.

    .PARAMETER Wait
    Wait for the Proxmox task to finish and return its final status, instead of returning the task ID (UPID) straight away.

    .PARAMETER TimeoutSeconds
    Maximum time to wait when -Wait is used. Defaults to 600 seconds.

    .EXAMPLE
    Stop-ProxmoxContainer -VMId 200 -Shutdown -Wait

    Shuts down container 200 cleanly.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [switch] $Shutdown,

        [switch] $Wait,

        [int] $TimeoutSeconds = 600
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        $action = if ($Shutdown) { 'shutdown' } else { 'stop' }
        if ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId", "Stop Proxmox container using $action")) {
            $upid = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path "/nodes/$resolvedNode/lxc/$VMId/status/$action"
            if ($Wait -and $upid) {
                Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $resolvedNode -UPID $upid -TimeoutSeconds $TimeoutSeconds
            }
            else {
                $upid
            }
        }
    }
}