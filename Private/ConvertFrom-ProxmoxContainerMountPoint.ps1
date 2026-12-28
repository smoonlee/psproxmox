function ConvertFrom-ProxmoxContainerMountPoint {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Name,

        [Parameter(Mandatory)]
        [string] $Value,

        [int] $VMId,

        [string] $Node,

        [object] $Connection
    )

    # 'local-lvm:vm-200-disk-1,mp=/data,backup=1,size=8G' or a bind mount such as '/srv/share,mp=/share'.
    $options = ConvertFrom-ProxmoxContainerPropertyString -Value $Value -DefaultKey volume
    $volume = [string] $options['volume']
    $storage = if ($volume -match '^([^/:]+):') { $Matches[1] } else { $null }
    $isRoot = $Name -eq 'rootfs'

    [pscustomobject][ordered]@{
        PSTypeName = 'PSProxmox.ContainerMountPoint'
        Name = $Name
        Index = if ($isRoot) { $null } else { [int] ($Name -replace '^mp', '') }
        MountPath = if ($isRoot) { '/' } else { $options['mp'] }
        Storage = $storage
        Volume = $volume
        SizeBytes = ConvertFrom-ProxmoxSize -Size ([string] $options['size'])
        # The root disk is always backed up; other mount points only with backup=1.
        Backup = $isRoot -or $options['backup'] -eq '1'
        ReadOnly = $options['ro'] -eq '1'
        IsBindMount = -not $storage
        VMId = $VMId
        Node = $Node
        Connection = if ($Connection) { $Connection.Id } else { $null }
        Raw = $Value
    }
}
