function Restore-ProxmoxContainerSnapshot {
    <#
    .SYNOPSIS
    Rolls a Proxmox LXC container back to a snapshot.

    .DESCRIPTION
    Returns a container's volumes and settings to a snapshot, discarding changes made since, similar to Hyper-V's Restore-VMSnapshot. A running container is stopped first. Asks for confirmation unless -Confirm:$false is used.

    .PARAMETER VMId
    ID of the container. Accepted from the pipeline by property name, so objects from Get-ProxmoxContainer can be piped in.

    .PARAMETER Node
    Proxmox node the container is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Name
    Name of the snapshot. Accepted from the pipeline by property name.

    .PARAMETER Start
    Start the container after rolling back.

    .PARAMETER Wait
    Wait for the Proxmox task to finish and return its final status, instead of returning the task ID (UPID) straight away.

    .PARAMETER TimeoutSeconds
    Maximum time to wait when -Wait is used. Defaults to 600 seconds.

    .EXAMPLE
    Get-ProxmoxContainerSnapshot -VMId 200 -Name before-upgrade | Restore-ProxmoxContainerSnapshot -Start -Wait

    Rolls container 200 back to the before-upgrade snapshot and starts it.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [string] $Name,

        [switch] $Start,

        [switch] $Wait,

        [int] $TimeoutSeconds = 600
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection

        $body = @{}
        if ($Start) { $body.start = $true }

        if ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId", "Roll container back to snapshot '$Name', discarding changes since it was taken")) {
            $upid = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path "/nodes/$resolvedNode/lxc/$VMId/snapshot/$([uri]::EscapeDataString($Name))/rollback" -Body $body
            if ($Wait -and $upid) {
                Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $resolvedNode -UPID $upid -TimeoutSeconds $TimeoutSeconds
            }
            else {
                $upid
            }
        }
    }
}
