function Get-ProxmoxFreeDriveSlot {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object] $Configuration,

        [Parameter(Mandatory)]
        [ValidateSet('IDE', 'SATA', 'SCSI', 'VirtIO')]
        [string] $ControllerType
    )

    # Highest device index Proxmox allows on each bus.
    $maximum = @{ IDE = 3; SATA = 5; SCSI = 30; VirtIO = 15 }[$ControllerType]
    $prefix = $ControllerType.ToLowerInvariant()

    for ($index = 0; $index -le $maximum; $index++) {
        if (-not $Configuration.PSObject.Properties["$prefix$index"]) {
            return $index
        }
    }

    throw "No free $ControllerType slot is left on this VM."
}
