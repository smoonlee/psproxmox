function Add-ProxmoxContainerMountPoint {
    <#
    .SYNOPSIS
    Adds a new volume to a Proxmox LXC container.

    .DESCRIPTION
    Creates a new volume on a storage and mounts it inside the container, similar to Hyper-V's Add-VMHardDiskDrive. By default the first free mount point slot is used. The command refuses a slot or mount path that is already in use. Unlike the root disk, mount points aren't included in backups unless -Backup is used.

    .PARAMETER VMId
    ID of the container. Accepted from the pipeline by property name, so objects from Get-ProxmoxContainer can be piped in.

    .PARAMETER Node
    Proxmox node the container is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Storage
    Storage to create the volume on, for example local-lvm.

    .PARAMETER SizeBytes
    Size of the new volume, for example 16GB. Must be a whole number of gigabytes.

    .PARAMETER MountPath
    Absolute path inside the container to mount the volume at, for example /srv/data.

    .PARAMETER Index
    Mount point slot, from 0 (mp0) to 255 (mp255). Defaults to the first free slot.

    .PARAMETER Backup
    Include the volume in backups made with Backup-ProxmoxVM.

    .PARAMETER ReadOnly
    Mount the volume read-only.

    .PARAMETER PassThru
    Return the new mount point.

    .EXAMPLE
    Add-ProxmoxContainerMountPoint -VMId 200 -Storage local-lvm -SizeBytes 32GB -MountPath /srv/data -Backup

    Adds a 32 GB volume at /srv/data that is included in backups.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('PSProxmox.ContainerMountPoint')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] $Storage,

        [Parameter(Mandatory)]
        [ValidateRange(1GB, 64TB)]
        [long] $SizeBytes,

        [Parameter(Mandatory)]
        [ValidatePattern('^/.*[^/]$')]
        [string] $MountPath,

        [ValidateRange(0, 255)]
        [int] $Index,

        [switch] $Backup,

        [switch] $ReadOnly,

        [switch] $PassThru
    )

    process {
        if ($SizeBytes % 1GB -ne 0) {
            throw '-SizeBytes must be a whole number of gigabytes, for example 16GB.'
        }

        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        $config = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/nodes/$resolvedNode/lxc/$VMId/config"

        $slot = if ($PSBoundParameters.ContainsKey('Index')) {
            $Index
        }
        else {
            0..255 | Where-Object { -not $config.PSObject.Properties["mp$_"] } | Select-Object -First 1
        }
        if ($null -eq $slot) {
            throw "Container $VMId already has the maximum of 256 mount points."
        }
        $key = "mp$slot"
        if ($config.PSObject.Properties[$key]) {
            throw "Container $VMId already has a mount point at $key. Pick another -Index."
        }

        $pathInUse = $config.PSObject.Properties |
            Where-Object Name -Match '^mp\d+$' |
            Where-Object { (ConvertFrom-ProxmoxContainerPropertyString -Value $_.Value)['mp'] -eq $MountPath } |
            Select-Object -First 1
        if ($pathInUse) {
            throw "Container $VMId already mounts something at '$MountPath' ($($pathInUse.Name))."
        }

        # 'storage:SIZE' with the size in GiB asks Proxmox to allocate a new volume.
        $options = [ordered]@{
            volume = "$Storage`:$([long] ($SizeBytes / 1GB))"
            mp = $MountPath
            backup = if ($Backup) { 1 } else { $null }
            ro = if ($ReadOnly) { 1 } else { $null }
        }
        $value = ConvertTo-ProxmoxContainerPropertyString -Options $options -DefaultKey volume

        if ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId/$key", "Add $($SizeBytes / 1GB) GB mount point at $MountPath on $Storage")) {
            Update-ProxmoxContainerConfig -Connection $resolvedConnection -Node $resolvedNode -VMId $VMId -Body @{ $key = $value } -Confirm:$false

            if ($PassThru) {
                Get-ProxmoxContainerMountPoint -VMId $VMId -Node $resolvedNode -Connection $resolvedConnection | Where-Object Name -EQ $key
            }
        }
    }
}
