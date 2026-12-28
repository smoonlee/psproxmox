function ConvertTo-ProxmoxDvdDrive {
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

    $mediaType = switch ($Drive.Volume) {
        'none' { 'None' }
        'cdrom' { 'PassThrough' }
        default { 'ISO' }
    }
    $path = if ($mediaType -eq 'ISO') { $Drive.Volume } else { $null }

    [pscustomobject][ordered]@{
        PSTypeName = 'PSProxmox.VMDvdDrive'
        VMId = $VMId
        Node = $Node
        Name = $Drive.Name
        ControllerType = $Drive.ControllerType
        ControllerLocation = $Drive.ControllerLocation
        DvdMediaType = $mediaType
        Path = $path
        Connection = $Connection.Id
    }
}
