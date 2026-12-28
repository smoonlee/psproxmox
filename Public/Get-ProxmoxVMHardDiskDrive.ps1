function Get-ProxmoxVMHardDiskDrive {
    <#
    .SYNOPSIS
    Gets the hard disks of a Proxmox virtual machine.

    .DESCRIPTION
    Returns one object per hard disk, with its controller, storage, volume, and size, similar to Hyper-V's Get-VMHardDiskDrive. DVD drives, the cloud-init drive, and EFI and TPM state disks are not included.

    .PARAMETER VMId
    ID of the virtual machine. Accepted from the pipeline by property name, so objects from Get-ProxmoxVM and similar commands can be piped in.

    .PARAMETER Node
    Proxmox node the VM is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Get-ProxmoxVMHardDiskDrive -VMId 101

    Lists the disks of VM 101.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    [OutputType('PSProxmox.VMHardDiskDrive')]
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
        $config = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/nodes/$resolvedNode/qemu/$VMId/config"

        ConvertFrom-ProxmoxDriveConfig -Configuration $config |
            Where-Object { -not $_.IsDvdDrive -and -not $_.IsCloudInit } |
            Sort-Object ControllerType, ControllerLocation |
            ForEach-Object { ConvertTo-ProxmoxHardDiskDrive -Drive $_ -VMId $VMId -Node $resolvedNode -Connection $resolvedConnection }
    }
}
