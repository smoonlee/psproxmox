function Move-ProxmoxContainer {
    <#
    .SYNOPSIS
    Migrates a Proxmox LXC container to another node.

    .DESCRIPTION
    Moves a container to another node in the cluster, similar to Hyper-V's Move-VM. Containers can't be live-migrated: a running container is moved in restart mode, which shuts it down, moves it, and starts it again on the destination, so expect a short outage. Stopped containers are moved offline. Volumes on local storage are copied to the destination.

    .PARAMETER VMId
    ID of the container. Accepted from the pipeline by property name, so objects from Get-ProxmoxContainer can be piped in.

    .PARAMETER Node
    Node the container is on now. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER DestinationNode
    Node to move the container to. Alias: DestinationHost.

    .PARAMETER DestinationStorage
    Storage on the destination node for the container's volumes. Defaults to the same storage names as on the source.

    .PARAMETER Wait
    Wait for the Proxmox task to finish and return its final status, instead of returning the task ID (UPID) straight away.

    .PARAMETER TimeoutSeconds
    Maximum time to wait when -Wait is used. Defaults to 3600 seconds.

    .EXAMPLE
    Move-ProxmoxContainer -VMId 200 -DestinationNode pve02 -Wait

    Moves container 200 to pve02, restarting it there if it was running.

    .EXAMPLE
    Get-ProxmoxContainer -Node pve01 | Move-ProxmoxContainer -DestinationNode pve02 -DestinationStorage local-zfs -Wait

    Moves every container from pve01 to pve02, placing their volumes on local-zfs.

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

        [Parameter(Mandatory)]
        [Alias('DestinationHost')]
        [ValidateNotNullOrEmpty()]
        [string] $DestinationNode,

        [string] $DestinationStorage,

        [switch] $Wait,

        [int] $TimeoutSeconds = 3600
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        $containerPath = "/nodes/$resolvedNode/lxc/$VMId"

        if ($DestinationNode -eq $resolvedNode) {
            throw "Container $VMId is already on node '$resolvedNode'."
        }

        # Containers can't be live-migrated. A running container is shut down, moved, and started again on the destination.
        $status = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "$containerPath/status/current"
        $running = $status.status -eq 'running'
        $body = @{ target = $DestinationNode }
        if ($running) { $body.restart = $true }
        if ($DestinationStorage) { $body['target-storage'] = $DestinationStorage }

        $mode = if ($running) { 'Restart-migrate running container (it is shut down and started again)' } else { 'Migrate container' }
        if ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId", "$mode to node '$DestinationNode'")) {
            $upid = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path "$containerPath/migrate" -Body $body
            if ($Wait -and $upid) {
                Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $resolvedNode -UPID $upid -TimeoutSeconds $TimeoutSeconds
            }
            else {
                $upid
            }
        }
    }
}
