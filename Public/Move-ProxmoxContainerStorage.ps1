function Move-ProxmoxContainerStorage {
    <#
    .SYNOPSIS
    Moves the volumes of a Proxmox LXC container to another storage.

    .DESCRIPTION
    Moves a container's root disk and mount points to another storage, similar to Hyper-V's Move-VMStorage. Without -Disk, every volume is moved; volumes already on the destination and bind mounts are skipped. The container must be stopped. By default the source volumes are deleted after the move. When several volumes are moved, each move is waited for before the next starts, because Proxmox locks the container during a move.

    .PARAMETER VMId
    ID of the container. Accepted from the pipeline by property name, so objects from Get-ProxmoxContainer can be piped in.

    .PARAMETER Node
    Proxmox node the container is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER DestinationStorage
    Storage to move the volumes to, for example local-zfs.

    .PARAMETER Disk
    A single volume to move: rootfs or a mount point such as mp0. Without it, all volumes are moved.

    .PARAMETER KeepSource
    Keep the source volumes; they remain on the container as unused disks.

    .PARAMETER Wait
    Wait for the move to finish and return its status.

    .PARAMETER TimeoutSeconds
    Maximum time to wait for each move. Defaults to 3600 seconds.

    .EXAMPLE
    Move-ProxmoxContainerStorage -VMId 200 -DestinationStorage local-zfs -Wait

    Moves all volumes of the stopped container 200 to local-zfs.

    .EXAMPLE
    Move-ProxmoxContainerStorage -VMId 200 -Disk mp0 -DestinationStorage nfs-data -KeepSource

    Copies mp0 to nfs-data and keeps the original as an unused disk.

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
        [ValidateNotNullOrEmpty()]
        [string] $DestinationStorage,

        [ValidatePattern('^(rootfs|mp\d{1,3})$')]
        [string] $Disk,

        [switch] $KeepSource,

        [switch] $Wait,

        [int] $TimeoutSeconds = 3600
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        $containerPath = "/nodes/$resolvedNode/lxc/$VMId"
        $config = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "$containerPath/config"

        # Bind and device mounts aren't volumes, so there is nothing to move.
        $volumes = @($config.PSObject.Properties |
                Where-Object Name -Match '^(rootfs|mp\d+)$' |
                Sort-Object { if ($_.Name -eq 'rootfs') { -1 } else { [int] ($_.Name -replace '^mp', '') } } |
                ForEach-Object { ConvertFrom-ProxmoxContainerMountPoint -Name $_.Name -Value $_.Value } |
                Where-Object { -not $_.IsBindMount })

        if ($Disk) {
            $volumes = @($volumes | Where-Object Name -EQ $Disk)
            if (-not $volumes) {
                throw "Container $VMId has no volume at $Disk."
            }
        }

        $toMove = @($volumes | Where-Object Storage -NE $DestinationStorage)
        if (-not $toMove) {
            Write-Verbose "Container $VMId has no volumes to move to $DestinationStorage."
            return
        }

        $status = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "$containerPath/status/current"
        if ($status.status -eq 'running') {
            throw "Container $VMId is running. Proxmox can only move the volumes of a stopped container; stop it first with Stop-ProxmoxContainer -Shutdown -Wait."
        }

        foreach ($volume in $toMove) {
            $body = @{ volume = $volume.Name; storage = $DestinationStorage; delete = -not $KeepSource }

            if ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId/$($volume.Name)", "Move $($volume.Volume) to $DestinationStorage")) {
                $upid = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path "$containerPath/move_volume" -Body $body
                # Proxmox locks the container while a volume moves, so wait before moving the next one.
                if ($upid -and ($Wait -or $toMove.Count -gt 1)) {
                    Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $resolvedNode -UPID $upid -TimeoutSeconds $TimeoutSeconds
                }
                else {
                    $upid
                }
            }
        }
    }
}
