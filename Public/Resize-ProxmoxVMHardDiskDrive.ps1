function Resize-ProxmoxVMHardDiskDrive {
    <#
    .SYNOPSIS
    Grows a hard disk of a Proxmox virtual machine.

    .DESCRIPTION
    Grows a disk to the given size, similar to Hyper-V's Resize-VHD. Proxmox cannot shrink disks. After growing a disk, extend the partition and file system inside the guest.

    .PARAMETER VMId
    ID of the virtual machine. Accepted from the pipeline by property name, so objects from Get-ProxmoxVM and similar commands can be piped in.

    .PARAMETER Node
    Proxmox node the VM is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER ControllerType
    Bus the disk is attached to: SCSI (default), VirtIO, SATA, or IDE. Accepted from the pipeline by property name.

    .PARAMETER ControllerLocation
    Slot number on the controller, for example 2 for ide2. Accepted from the pipeline by property name.

    .PARAMETER SizeBytes
    New total size of the disk in bytes, for example 100GB. Must be at least the current size.

    .PARAMETER Wait
    Wait for the Proxmox task to finish and return its final status, instead of returning the task ID (UPID) straight away.

    .PARAMETER TimeoutSeconds
    Maximum time to wait when -Wait is used. Defaults to 600 seconds.

    .EXAMPLE
    Resize-ProxmoxVMHardDiskDrive -VMId 101 -ControllerLocation 0 -SizeBytes 100GB -Wait

    Grows scsi0 of VM 101 to 100 GB.

    .EXAMPLE
    Get-ProxmoxVMHardDiskDrive -VMId 101 | Where-Object Name -EQ scsi0 | Resize-ProxmoxVMHardDiskDrive -SizeBytes 100GB

    Does the same using the pipeline.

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

        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateSet('SCSI', 'VirtIO', 'SATA', 'IDE')]
        [string] $ControllerType = 'SCSI',

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(0, 30)]
        [int] $ControllerLocation,

        [Parameter(Mandatory)]
        [ValidateRange(1MB, 64TB)]
        [long] $SizeBytes,

        [switch] $Wait,

        [int] $TimeoutSeconds = 600
    )

    process {
        if ($SizeBytes % 1MB -ne 0) {
            throw '-SizeBytes must be a whole number of megabytes, for example 64GB.'
        }

        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        $vmPath = "/nodes/$resolvedNode/qemu/$VMId"
        $key = "$($ControllerType.ToLowerInvariant())$ControllerLocation"

        $config = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "$vmPath/config"
        $drive = ConvertFrom-ProxmoxDriveConfig -Configuration $config | Where-Object Name -EQ $key
        if (-not $drive -or $drive.IsDvdDrive -or $drive.IsCloudInit) {
            throw "VM $VMId has no hard disk at $key."
        }

        # Proxmox can only grow disks.
        $currentBytes = ConvertFrom-ProxmoxSize -Size $drive.Options['size']
        if ($currentBytes -and $SizeBytes -lt $currentBytes) {
            throw "Disks can't be shrunk: $key is $($currentBytes / 1GB) GB and the requested size is $($SizeBytes / 1GB) GB."
        }
        if ($currentBytes -eq $SizeBytes) {
            Write-Verbose "$key is already $($SizeBytes / 1GB) GB."
            return
        }

        $size = if ($SizeBytes % 1GB -eq 0) { "$($SizeBytes / 1GB)G" } else { "$($SizeBytes / 1MB)M" }
        if ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId/$key", "Resize disk to $size")) {
            $upid = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Put -Path "$vmPath/resize" -Body @{ disk = $key; size = $size }
            if ($Wait -and $upid -like 'UPID:*') {
                Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $resolvedNode -UPID $upid -TimeoutSeconds $TimeoutSeconds
            }
            else {
                $upid
            }
        }
    }
}
