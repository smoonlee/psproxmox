function ConvertTo-ProxmoxHardDiskDrive {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object] $Drive,

        [Parameter(Mandatory)]
        [int] $VMId,

        [Parameter(Mandatory)]
        [string] $Node,

        [Parameter(Mandatory)]
        [object] $Connection
    )

    $storage = if ($Drive.Volume -match '^([^:/]+):') { $Matches[1] } else { $null }
    $format = if ($Drive.Options['format']) { $Drive.Options['format'] } elseif ($Drive.Volume -match '\.(qcow2|raw|vmdk)$') { $Matches[1] } else { $null }

    [pscustomobject][ordered]@{
        PSTypeName = 'PSProxmox.VMHardDiskDrive'
        VMId = $VMId
        Node = $Node
        Name = $Drive.Name
        ControllerType = $Drive.ControllerType
        ControllerLocation = $Drive.ControllerLocation
        Storage = $storage
        Path = $Drive.Volume
        SizeBytes = ConvertFrom-ProxmoxSize -Size $Drive.Options['size']
        Format = $format
        SSD = $Drive.Options['ssd'] -eq '1'
        Discard = $Drive.Options['discard'] -eq 'on'
        Connection = $Connection.Id
    }
}
