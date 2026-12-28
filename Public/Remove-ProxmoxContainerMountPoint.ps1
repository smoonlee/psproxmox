function Remove-ProxmoxContainerMountPoint {
    <#
    .SYNOPSIS
    Removes a mount point from a Proxmox LXC container.

    .DESCRIPTION
    Unmounts a mount point from a container, similar to Hyper-V's Remove-VMHardDiskDrive. By default the volume is kept and shown as an unused disk on the container. Use -DeleteDisk to also delete the volume and its data. The root disk can't be removed. Asks for confirmation unless -Confirm:$false is used.

    .PARAMETER VMId
    ID of the container. Accepted from the pipeline by property name, so objects from Get-ProxmoxContainer can be piped in.

    .PARAMETER Node
    Proxmox node the container is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Index
    Slot of the mount point to remove, for example 1 for mp1. Accepted from the pipeline by property name.

    .PARAMETER DeleteDisk
    Also delete the volume and its data. Ignored for bind and device mounts, whose host paths are never deleted.

    .EXAMPLE
    Remove-ProxmoxContainerMountPoint -VMId 200 -Index 1 -DeleteDisk

    Removes mp1 from container 200 and deletes its volume.

    .EXAMPLE
    Get-ProxmoxContainerMountPoint -VMId 200 | Where-Object MountPath -EQ /scratch | Remove-ProxmoxContainerMountPoint -DeleteDisk -Confirm:$false

    Removes and deletes the volume mounted at /scratch without asking.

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
        [ValidateRange(0, 255)]
        [int] $Index,

        [switch] $DeleteDisk
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        $configPath = "/nodes/$resolvedNode/lxc/$VMId/config"
        $key = "mp$Index"

        # The root disk's Index is empty, which PowerShell would bind as 0 (mp0).
        if ($PSItem -and @($PSItem.PSObject.TypeNames) -contains 'PSProxmox.ContainerMountPoint' -and $PSItem.Name -eq 'rootfs') {
            Write-Error -Message "The root disk (rootfs) of container $VMId can't be removed." -Category InvalidArgument -TargetObject $PSItem -ErrorId 'RootDiskNotRemovable'
            return
        }
        $config = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path $configPath
        if (-not $config.PSObject.Properties[$key]) {
            throw "Container $VMId has no mount point at $key. The root disk (rootfs) can't be removed."
        }
        $mountPoint = ConvertFrom-ProxmoxContainerMountPoint -Name $key -Value $config.$key
        $deleteVolume = $DeleteDisk -and -not $mountPoint.IsBindMount
        if ($DeleteDisk -and $mountPoint.IsBindMount) {
            Write-Warning "$key is a bind or device mount of '$($mountPoint.Volume)'; only the mount is removed, nothing on the host is deleted."
        }

        $action = if ($deleteVolume) {
            "Remove mount point $($mountPoint.MountPath) and delete $($mountPoint.Volume)"
        }
        else {
            "Remove mount point $($mountPoint.MountPath)$(if (-not $mountPoint.IsBindMount) { " (volume $($mountPoint.Volume) is kept as an unused disk)" })"
        }

        if ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId/$key", $action)) {
            # Removing a mount point leaves its volume on the container as 'unusedN'; deleting that entry destroys the volume.
            Update-ProxmoxContainerConfig -Connection $resolvedConnection -Node $resolvedNode -VMId $VMId -Body @{ delete = $key } -Confirm:$false

            if ($deleteVolume) {
                $updated = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path $configPath
                $unused = $updated.PSObject.Properties |
                    Where-Object { $_.Name -match '^unused\d+$' -and ("$($_.Value)" -split ',')[0] -eq $mountPoint.Volume } |
                    Select-Object -First 1
                if ($unused) {
                    Update-ProxmoxContainerConfig -Connection $resolvedConnection -Node $resolvedNode -VMId $VMId -Body @{ delete = $unused.Name } -Confirm:$false
                }
                else {
                    Write-Warning "Removed $key, but couldn't find $($mountPoint.Volume) among the container's unused disks to delete it. If the container is running, the change may be pending until it restarts."
                }
            }
        }
    }
}
