function Resize-ProxmoxContainerDisk {
    <#
    .SYNOPSIS
    Grows the root disk or a mount point of a Proxmox LXC container.

    .DESCRIPTION
    Grows a container volume to the given size, similar to Hyper-V's Resize-VHD. Proxmox also grows the file system, so no work is needed inside the container. Volumes can't be shrunk. A mount point piped in from Get-ProxmoxContainerMountPoint is resized; a container piped in has its root disk resized.

    .PARAMETER VMId
    ID of the container. Accepted from the pipeline by property name, so objects from Get-ProxmoxContainer can be piped in.

    .PARAMETER Node
    Proxmox node the container is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Disk
    Volume to grow: rootfs (default) or a mount point such as mp0.

    .PARAMETER SizeBytes
    New total size of the volume, for example 32GB. Must be a whole number of megabytes and at least the current size.

    .PARAMETER Wait
    Wait for the Proxmox task to finish and return its final status, instead of returning the task ID (UPID) straight away.

    .PARAMETER TimeoutSeconds
    Maximum time to wait when -Wait is used. Defaults to 600 seconds.

    .EXAMPLE
    Resize-ProxmoxContainerDisk -VMId 200 -SizeBytes 32GB

    Grows the root disk of container 200 to 32 GB.

    .EXAMPLE
    Resize-ProxmoxContainerDisk -VMId 200 -Disk mp0 -SizeBytes 100GB -Wait

    Grows mp0 to 100 GB and waits for the task.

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

        [ValidatePattern('^(rootfs|mp\d{1,3})$')]
        [string] $Disk = 'rootfs',

        [Parameter(Mandatory)]
        [ValidateRange(1MB, 64TB)]
        [long] $SizeBytes,

        [switch] $Wait,

        [int] $TimeoutSeconds = 600
    )

    process {
        if ($SizeBytes % 1MB -ne 0) {
            throw '-SizeBytes must be a whole number of megabytes, for example 16GB.'
        }

        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        $containerPath = "/nodes/$resolvedNode/lxc/$VMId"

        # Container objects also have a Name (their host name), so take the disk from piped mount points only.
        $diskName = $Disk
        if (-not $PSBoundParameters.ContainsKey('Disk') -and $PSItem -and @($PSItem.PSObject.TypeNames) -contains 'PSProxmox.ContainerMountPoint') {
            $diskName = $PSItem.Name
        }

        $config = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "$containerPath/config"
        if (-not $config.PSObject.Properties[$diskName]) {
            throw "Container $VMId has no disk named $diskName."
        }
        $mountPoint = ConvertFrom-ProxmoxContainerMountPoint -Name $diskName -Value $config.$diskName
        if ($mountPoint.IsBindMount) {
            throw "$diskName of container $VMId is a bind or device mount, not a volume, so it can't be resized."
        }

        # Proxmox can only grow disks.
        $currentBytes = $mountPoint.SizeBytes
        if ($currentBytes -and $SizeBytes -lt $currentBytes) {
            throw "Disks can't be shrunk: $diskName is $($currentBytes / 1GB) GB and the requested size is $($SizeBytes / 1GB) GB."
        }
        if ($currentBytes -eq $SizeBytes) {
            Write-Verbose "$diskName is already $($SizeBytes / 1GB) GB."
            return
        }

        $size = if ($SizeBytes % 1GB -eq 0) { "$($SizeBytes / 1GB)G" } else { "$($SizeBytes / 1MB)M" }
        if ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId/$diskName", "Resize container disk to $size")) {
            $upid = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Put -Path "$containerPath/resize" -Body @{ disk = $diskName; size = $size }
            if ($Wait -and $upid -like 'UPID:*') {
                Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $resolvedNode -UPID $upid -TimeoutSeconds $TimeoutSeconds
            }
            else {
                $upid
            }
        }
    }
}
