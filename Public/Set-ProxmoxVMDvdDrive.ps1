function Set-ProxmoxVMDvdDrive {
    <#
    .SYNOPSIS
    Inserts or ejects the media of a Proxmox VM CD/DVD drive.

    .DESCRIPTION
    Inserts an ISO into a CD/DVD drive, or ejects it when -Path is empty or $null, similar to Hyper-V's Set-VMDvdDrive. Only CD/DVD drives can be changed.

    .PARAMETER VMId
    ID of the virtual machine. Accepted from the pipeline by property name, so objects from Get-ProxmoxVM and similar commands can be piped in.

    .PARAMETER Node
    Proxmox node the VM is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER ControllerType
    Bus the drive is attached to: IDE (default), SATA, or SCSI. Accepted from the pipeline by property name.

    .PARAMETER ControllerLocation
    Slot number on the controller, for example 2 for ide2. Accepted from the pipeline by property name.

    .PARAMETER Path
    ISO to insert, for example local:iso/virtio-win.iso. Use $null or an empty string to eject.

    .PARAMETER PassThru
    Return the changed drive.

    .EXAMPLE
    Set-ProxmoxVMDvdDrive -VMId 101 -ControllerLocation 2 -Path local:iso/virtio-win.iso

    Inserts the VirtIO drivers ISO in ide2.

    .EXAMPLE
    Get-ProxmoxVMDvdDrive -VMId 101 | Set-ProxmoxVMDvdDrive -Path $null

    Ejects every CD/DVD drive of VM 101.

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

        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateSet('IDE', 'SATA', 'SCSI')]
        [string] $ControllerType = 'IDE',

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(0, 30)]
        [int] $ControllerLocation,

        [AllowNull()]
        [AllowEmptyString()]
        [string] $Path,

        [switch] $PassThru
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        $configPath = "/nodes/$resolvedNode/qemu/$VMId/config"
        $key = "$($ControllerType.ToLowerInvariant())$ControllerLocation"

        # Refuse to touch anything that isn't a DVD drive, so a typo can't replace a disk.
        $config = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path $configPath
        $drive = ConvertFrom-ProxmoxDriveConfig -Configuration $config | Where-Object Name -EQ $key
        if (-not $drive -or -not $drive.IsDvdDrive -or $drive.IsCloudInit) {
            throw "VM $VMId has no DVD drive at $key."
        }

        $volume = if ($Path) { $Path } else { 'none' }
        $action = if ($Path) { "Insert $Path" } else { 'Eject media' }
        if ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId/$key", $action)) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Put -Path $configPath -Body @{ $key = "$volume,media=cdrom" } | Out-Null

            if ($PassThru) {
                Get-ProxmoxVMDvdDrive -VMId $VMId -Node $resolvedNode -Connection $resolvedConnection | Where-Object Name -EQ $key
            }
        }
    }
}
