function Remove-ProxmoxVMHardDiskDrive {
    <#
    .SYNOPSIS
    Removes a hard disk from a Proxmox virtual machine.

    .DESCRIPTION
    Detaches a disk from a VM. By default the volume is kept and shown as an unused disk on the VM, like Hyper-V's Remove-VMHardDiskDrive. Use -DeleteDisk to also delete the volume and its data. Asks for confirmation unless -Confirm:$false is used.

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

    .PARAMETER DeleteDisk
    Also delete the disk volume and its data.

    .EXAMPLE
    Remove-ProxmoxVMHardDiskDrive -VMId 101 -ControllerLocation 1 -DeleteDisk

    Removes scsi1 from VM 101 and deletes it.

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

        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateSet('SCSI', 'VirtIO', 'SATA', 'IDE')]
        [string] $ControllerType = 'SCSI',

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(0, 30)]
        [int] $ControllerLocation,

        [switch] $DeleteDisk
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        $configPath = "/nodes/$resolvedNode/qemu/$VMId/config"
        $key = "$($ControllerType.ToLowerInvariant())$ControllerLocation"

        $config = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path $configPath
        $drive = ConvertFrom-ProxmoxDriveConfig -Configuration $config | Where-Object Name -EQ $key
        if (-not $drive -or $drive.IsDvdDrive -or $drive.IsCloudInit) {
            throw "VM $VMId has no hard disk at $key."
        }

        $action = if ($DeleteDisk) { "Remove disk and delete $($drive.Volume)" } else { "Detach disk $($drive.Volume) (kept as an unused disk)" }
        if ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId/$key", $action)) {
            # Detaching leaves the volume on the VM as 'unusedN'; deleting that entry destroys the volume.
            Update-ProxmoxVMConfig -Connection $resolvedConnection -Node $resolvedNode -VMId $VMId -Body @{ delete = $key } -Confirm:$false

            if ($DeleteDisk) {
                $updated = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path $configPath
                $unused = $updated.PSObject.Properties |
                    Where-Object { $_.Name -match '^unused\d+$' -and ("$($_.Value)" -split ',')[0] -eq $drive.Volume } |
                    Select-Object -First 1
                if ($unused) {
                    Update-ProxmoxVMConfig -Connection $resolvedConnection -Node $resolvedNode -VMId $VMId -Body @{ delete = $unused.Name } -Confirm:$false
                }
                else {
                    Write-Warning "Detached $key, but couldn't find $($drive.Volume) among the VM's unused disks to delete it."
                }
            }
        }
    }
}
