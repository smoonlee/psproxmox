function Move-ProxmoxVMStorage {
    <#
    .SYNOPSIS
    Moves the disks of a Proxmox virtual machine to another storage.

    .DESCRIPTION
    Moves a VM's disks to another storage, similar to Hyper-V's Move-VMStorage. Without -ControllerLocation, every hard disk and the EFI and TPM state disks are moved; disks already on the destination are skipped. Running VMs can be moved. By default the source volumes are deleted after the move. When several disks are moved, each move is waited for before the next starts, because Proxmox locks the VM during a move.

    .PARAMETER VMId
    ID of the virtual machine. Accepted from the pipeline by property name, so objects from Get-ProxmoxVM and similar commands can be piped in.

    .PARAMETER Node
    Proxmox node the VM is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER DestinationStorage
    Storage to move the disks to, for example local-lvm.

    .PARAMETER ControllerType
    Bus of a single disk to move: SCSI (default), VirtIO, SATA, or IDE. Accepted from the pipeline by property name.

    .PARAMETER ControllerLocation
    Slot of a single disk to move. Without it, all disks are moved. Accepted from the pipeline by property name.

    .PARAMETER Format
    Disk format on the destination: Raw, Qcow2, or Vmdk.

    .PARAMETER KeepSource
    Keep the source volumes; they remain on the VM as unused disks.

    .PARAMETER Wait
    Wait for the move to finish and return its status.

    .PARAMETER TimeoutSeconds
    Maximum time to wait for each move. Defaults to 3600 seconds.

    .EXAMPLE
    Move-ProxmoxVMStorage -VMId 100 -DestinationStorage local-lvm -Wait

    Moves all disks of VM 100 to local-lvm.

    .EXAMPLE
    Get-ProxmoxVMHardDiskDrive -VMId 100 | Where-Object Name -EQ scsi1 | Move-ProxmoxVMStorage -DestinationStorage ceph

    Moves only scsi1 to ceph.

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
        [string] $DestinationStorage,

        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateSet('SCSI', 'VirtIO', 'SATA', 'IDE')]
        [string] $ControllerType = 'SCSI',

        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateRange(0, 30)]
        [int] $ControllerLocation,

        [ValidateSet('Raw', 'Qcow2', 'Vmdk')]
        [string] $Format,

        [switch] $KeepSource,

        [switch] $Wait,

        [int] $TimeoutSeconds = 3600
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        $vmPath = "/nodes/$resolvedNode/qemu/$VMId"
        $config = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "$vmPath/config"

        # Without a controller location, move every disk, including EFI and TPM state, like Hyper-V's Move-VMStorage.
        $disks = @(ConvertFrom-ProxmoxDriveConfig -Configuration $config | Where-Object { -not $_.IsDvdDrive -and -not $_.IsCloudInit } | ForEach-Object { [pscustomobject]@{ Name = $_.Name; Volume = $_.Volume } })
        foreach ($stateDisk in 'efidisk0', 'tpmstate0') {
            if ($config.PSObject.Properties[$stateDisk]) {
                $disks += [pscustomobject]@{ Name = $stateDisk; Volume = ("$($config.$stateDisk)" -split ',')[0] }
            }
        }

        if ($PSBoundParameters.ContainsKey('ControllerLocation')) {
            $key = "$($ControllerType.ToLowerInvariant())$ControllerLocation"
            $disks = @($disks | Where-Object Name -EQ $key)
            if (-not $disks) {
                throw "VM $VMId has no hard disk at $key."
            }
        }

        $toMove = @($disks | Where-Object { ($_.Volume -split ':')[0] -ne $DestinationStorage })
        if (-not $toMove) {
            Write-Verbose "VM $VMId has no disks to move to $DestinationStorage."
            return
        }

        foreach ($disk in $toMove) {
            $body = @{ disk = $disk.Name; storage = $DestinationStorage; delete = -not $KeepSource }
            if ($Format) { $body.format = $Format.ToLowerInvariant() }

            if ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId/$($disk.Name)", "Move $($disk.Volume) to $DestinationStorage")) {
                $upid = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path "$vmPath/move_disk" -Body $body
                # Proxmox locks the VM while a disk moves, so wait before moving the next one.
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