function ConvertFrom-ProxmoxDriveConfig {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object] $Configuration
    )

    $controllerTypes = @{ ide = 'IDE'; sata = 'SATA'; scsi = 'SCSI'; virtio = 'VirtIO' }

    foreach ($property in $Configuration.PSObject.Properties) {
        if ($property.Name -notmatch '^(ide|sata|scsi|virtio)(\d+)$') {
            continue
        }

        $bus = $Matches[1]
        $index = [int] $Matches[2]
        $segments = "$($property.Value)" -split ','
        $options = @{}
        foreach ($segment in $segments | Select-Object -Skip 1) {
            $key, $value = $segment -split '=', 2
            $options[$key] = $value
        }

        [pscustomobject]@{
            Name = $property.Name
            ControllerType = $controllerTypes[$bus]
            ControllerLocation = $index
            Volume = $segments[0]
            Options = $options
            IsDvdDrive = $options['media'] -eq 'cdrom'
            IsCloudInit = $segments[0] -like '*cloudinit*'
            Raw = [string] $property.Value
        }
    }
}
