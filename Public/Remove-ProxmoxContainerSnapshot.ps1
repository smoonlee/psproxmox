function Remove-ProxmoxContainerSnapshot {
    <#
    .SYNOPSIS
    Deletes a snapshot of a Proxmox LXC container.

    .DESCRIPTION
    Deletes a snapshot. The container's current state is not changed.

    .PARAMETER VMId
    ID of the container. Accepted from the pipeline by property name, so objects from Get-ProxmoxContainer can be piped in.

    .PARAMETER Node
    Proxmox node the container is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Name
    Name of the snapshot. Accepted from the pipeline by property name.

    .PARAMETER Wait
    Wait for the Proxmox task to finish and return its final status, instead of returning the task ID (UPID) straight away.

    .PARAMETER TimeoutSeconds
    Maximum time to wait when -Wait is used. Defaults to 600 seconds.

    .EXAMPLE
    Remove-ProxmoxContainerSnapshot -VMId 200 -Name before-upgrade

    Deletes the before-upgrade snapshot of container 200.

    .EXAMPLE
    Get-ProxmoxContainerSnapshot -VMId 200 | Remove-ProxmoxContainerSnapshot -Wait

    Deletes all snapshots of container 200, one after another.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [string] $Name,

        [switch] $Wait,

        [int] $TimeoutSeconds = 600
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection

        if ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId", "Remove container snapshot '$Name'")) {
            $upid = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Delete -Path "/nodes/$resolvedNode/lxc/$VMId/snapshot/$([uri]::EscapeDataString($Name))"
            if ($Wait -and $upid) {
                Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $resolvedNode -UPID $upid -TimeoutSeconds $TimeoutSeconds
            }
            else {
                $upid
            }
        }
    }
}
