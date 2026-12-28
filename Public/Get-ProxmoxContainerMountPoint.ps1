function Get-ProxmoxContainerMountPoint {
    <#
    .SYNOPSIS
    Gets the root disk and mount points of a Proxmox LXC container.

    .DESCRIPTION
    Returns the container's root disk (rootfs, mounted at /) and its mount points (mp0, mp1, ...), similar to Hyper-V's Get-VMHardDiskDrive. Each object shows the mount path, storage, volume, size, and whether it is backed up or read-only. Bind and device mounts of host paths have no storage and IsBindMount set. The root disk is always backed up; other mount points only when Backup is set.

    .PARAMETER VMId
    ID of the container. Accepted from the pipeline by property name, so objects from Get-ProxmoxContainer can be piped in.

    .PARAMETER Node
    Proxmox node the container is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Get-ProxmoxContainerMountPoint -VMId 200

    Lists the root disk and mount points of container 200.

    .EXAMPLE
    Get-ProxmoxContainer | Get-ProxmoxContainerMountPoint | Where-Object { -not $_.Backup }

    Finds container volumes that backups skip.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    [OutputType('PSProxmox.ContainerMountPoint')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        $config = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/nodes/$resolvedNode/lxc/$VMId/config"

        $config.PSObject.Properties |
            Where-Object Name -Match '^(rootfs|mp\d+)$' |
            Sort-Object { if ($_.Name -eq 'rootfs') { -1 } else { [int] ($_.Name -replace '^mp', '') } } |
            ForEach-Object {
                ConvertFrom-ProxmoxContainerMountPoint -Name $_.Name -Value $_.Value -VMId $VMId -Node $resolvedNode -Connection $resolvedConnection
            }
    }
}
