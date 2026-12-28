function Add-ProxmoxVMHardDiskDrive {
    <#
    .SYNOPSIS
    Adds a new hard disk to a Proxmox virtual machine.

    .DESCRIPTION
    Creates a disk on a storage and attaches it to a VM, in the first free slot of the controller unless -ControllerLocation is given.

    .PARAMETER VMId
    ID of the virtual machine. Accepted from the pipeline by property name, so objects from Get-ProxmoxVM and similar commands can be piped in.

    .PARAMETER Node
    Proxmox node the VM is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Storage
    Storage to create the disk on, for example local-lvm.

    .PARAMETER SizeBytes
    Size of the disk in bytes, for example 64GB. Must be a whole number of gigabytes.

    .PARAMETER ControllerType
    Bus to attach the disk to: SCSI (default), VirtIO, SATA, or IDE.

    .PARAMETER ControllerLocation
    Slot on the controller. Defaults to the first free slot.

    .PARAMETER Format
    Disk format: Raw, Qcow2, or Vmdk. Defaults to the storage's format.

    .PARAMETER SSD
    Present the disk to the guest as an SSD.

    .PARAMETER Discard
    Enable discard (TRIM).

    .PARAMETER PassThru
    Return the new disk.

    .EXAMPLE
    Add-ProxmoxVMHardDiskDrive -VMId 101 -Storage local-lvm -SizeBytes 100GB -Discard

    Adds a 100 GB disk to VM 101.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('PSProxmox.VMHardDiskDrive')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [Parameter(Mandatory)]
        [string] $Storage,

        [Parameter(Mandatory)]
        [ValidateRange(1GB, 64TB)]
        [long] $SizeBytes,

        [ValidateSet('SCSI', 'VirtIO', 'SATA', 'IDE')]
        [string] $ControllerType = 'SCSI',

        [ValidateRange(0, 30)]
        [int] $ControllerLocation,

        [ValidateSet('Raw', 'Qcow2', 'Vmdk')]
        [string] $Format,

        [switch] $SSD,

        [switch] $Discard,

        [switch] $PassThru
    )

    process {
        if ($SizeBytes % 1GB -ne 0) {
            throw '-SizeBytes must be a whole number of gigabytes, for example 64GB.'
        }

        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        $configPath = "/nodes/$resolvedNode/qemu/$VMId/config"
        $config = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path $configPath

        $location = if ($PSBoundParameters.ContainsKey('ControllerLocation')) {
            $ControllerLocation
        }
        else {
            Get-ProxmoxFreeDriveSlot -Configuration $config -ControllerType $ControllerType
        }
        $key = "$($ControllerType.ToLowerInvariant())$location"
        if ($config.PSObject.Properties[$key]) {
            throw "VM $VMId already has a device at $key."
        }

        $diskParameters = @{ Storage = $Storage; SizeGB = [int] ($SizeBytes / 1GB); SSD = $SSD; Discard = $Discard }
        if ($Format) { $diskParameters.Format = $Format }
        $value = Format-ProxmoxDisk @diskParameters

        if ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId/$key", "Add $($SizeBytes / 1GB) GB disk on $Storage")) {
            Update-ProxmoxVMConfig -Connection $resolvedConnection -Node $resolvedNode -VMId $VMId -Body @{ $key = $value } -Confirm:$false

            if ($PassThru) {
                Get-ProxmoxVMHardDiskDrive -VMId $VMId -Node $resolvedNode -Connection $resolvedConnection | Where-Object Name -EQ $key
            }
        }
    }
}
