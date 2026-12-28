function Checkpoint-ProxmoxContainer {
    <#
    .SYNOPSIS
    Creates a snapshot of a Proxmox LXC container.

    .DESCRIPTION
    Creates a snapshot of a container's volumes and settings, similar to Hyper-V's Checkpoint-VM. Containers have no memory state, so a snapshot of a running container captures its disks only; restoring it leaves the container stopped unless Restore-ProxmoxContainerSnapshot -Start is used. The container's volumes must be on storage that supports snapshots, such as LVM-thin, ZFS, or Ceph.

    .PARAMETER VMId
    ID of the container. Accepted from the pipeline by property name, so objects from Get-ProxmoxContainer can be piped in.

    .PARAMETER Node
    Proxmox node the container is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER SnapshotName
    Name of the snapshot: a letter followed by letters, digits, hyphens, or underscores, up to 40 characters. Defaults to snap-<date>-<time>.

    .PARAMETER Description
    Notes for the snapshot. Alias: Notes.

    .PARAMETER PassThru
    Wait for the snapshot and return it.

    .PARAMETER Wait
    Wait for the Proxmox task to finish and return its final status, instead of returning the task ID (UPID) straight away.

    .PARAMETER TimeoutSeconds
    Maximum time to wait when -Wait is used. Defaults to 600 seconds.

    .EXAMPLE
    Checkpoint-ProxmoxContainer -VMId 200 -SnapshotName before-upgrade -Notes 'Before upgrade' -PassThru

    Snapshots container 200 and returns the snapshot.

    .EXAMPLE
    Get-ProxmoxContainer web* | Checkpoint-ProxmoxContainer -Wait

    Snapshots every container whose name starts with web, one after another.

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

        # Proxmox snapshot names: a letter, then letters, digits, '-' or '_', up to 40 characters.
        [ValidatePattern('^[A-Za-z][A-Za-z0-9_-]{0,39}$')]
        [string] $SnapshotName,

        [Alias('Notes')]
        [string] $Description,

        [switch] $PassThru,

        [switch] $Wait,

        [int] $TimeoutSeconds = 600
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        $name = if ($SnapshotName) { $SnapshotName } else { 'snap-{0:yyyyMMdd-HHmmss}' -f (Get-Date) }

        $body = @{ snapname = $name }
        if ($Description) { $body.description = $Description }

        if ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId", "Create container snapshot '$name'")) {
            $upid = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path "/nodes/$resolvedNode/lxc/$VMId/snapshot" -Body $body
            $task = $null
            if (($Wait -or $PassThru) -and $upid) {
                $task = Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $resolvedNode -UPID $upid -TimeoutSeconds $TimeoutSeconds
            }

            if ($PassThru) {
                Get-ProxmoxContainerSnapshot -VMId $VMId -Node $resolvedNode -Connection $resolvedConnection -Name $name
            }
            elseif ($Wait) {
                $task
            }
            else {
                $upid
            }
        }
    }
}
