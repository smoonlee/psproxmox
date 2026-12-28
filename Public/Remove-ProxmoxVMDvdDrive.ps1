function Remove-ProxmoxVMDvdDrive {
    <#
    .SYNOPSIS
    Removes a CD/DVD drive from a Proxmox virtual machine.

    .DESCRIPTION
    Removes a CD/DVD drive. Only CD/DVD drives can be removed with this command.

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

    .EXAMPLE
    Remove-ProxmoxVMDvdDrive -VMId 101 -ControllerLocation 0

    Removes ide0 from VM 101.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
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
        [int] $ControllerLocation
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        $configPath = "/nodes/$resolvedNode/qemu/$VMId/config"
        $key = "$($ControllerType.ToLowerInvariant())$ControllerLocation"

        $config = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path $configPath
        $drive = ConvertFrom-ProxmoxDriveConfig -Configuration $config | Where-Object Name -EQ $key
        if (-not $drive -or -not $drive.IsDvdDrive -or $drive.IsCloudInit) {
            throw "VM $VMId has no DVD drive at $key."
        }

        if ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId/$key", 'Remove DVD drive')) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Put -Path $configPath -Body @{ delete = $key } | Out-Null
        }
    }
}
