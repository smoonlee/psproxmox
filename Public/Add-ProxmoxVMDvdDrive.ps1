function Add-ProxmoxVMDvdDrive {
    <#
    .SYNOPSIS
    Adds a CD/DVD drive to a Proxmox virtual machine.

    .DESCRIPTION
    Adds a CD/DVD drive, optionally with an ISO inserted, in the first free slot of the controller unless -ControllerLocation is given.

    .PARAMETER VMId
    ID of the virtual machine. Accepted from the pipeline by property name, so objects from Get-ProxmoxVM and similar commands can be piped in.

    .PARAMETER Node
    Proxmox node the VM is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Path
    ISO to insert, for example local:iso/virtio-win.iso. If omitted, the drive is empty.

    .PARAMETER ControllerType
    Bus to attach the drive to: IDE (default), SATA, or SCSI.

    .PARAMETER ControllerLocation
    Slot on the controller. Defaults to the first free slot.

    .PARAMETER PassThru
    Return the new drive.

    .EXAMPLE
    Add-ProxmoxVMDvdDrive -VMId 101 -Path local:iso/virtio-win.iso

    Adds a drive with the VirtIO drivers ISO to VM 101.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('PSProxmox.VMDvdDrive')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [string] $Path,

        [ValidateSet('IDE', 'SATA', 'SCSI')]
        [string] $ControllerType = 'IDE',

        [ValidateRange(0, 30)]
        [int] $ControllerLocation,

        [switch] $PassThru
    )

    process {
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

        $volume = if ($Path) { $Path } else { 'none' }
        if ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId/$key", "Add DVD drive ($volume)")) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Put -Path $configPath -Body @{ $key = "$volume,media=cdrom" } | Out-Null

            if ($PassThru) {
                Get-ProxmoxVMDvdDrive -VMId $VMId -Node $resolvedNode -Connection $resolvedConnection | Where-Object Name -EQ $key
            }
        }
    }
}
