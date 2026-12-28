function ConvertTo-ProxmoxStorageConfig {
    [CmdletBinding()]
    [OutputType('PSProxmox.StorageConfig')]
    param(
        [Parameter(Mandatory)]
        [object] $InputObject,

        [Parameter(Mandatory)]
        [object] $Connection,

        [string] $Name
    )

    $splitList = {
        param($Value)
        if ($null -eq $Value -or "$Value" -eq '') {
            return [string[]] @()
        }
        [string[]] @("$Value" -split '[,;\s]+' | Where-Object { $_ })
    }

    $monitors = & $splitList $InputObject.monhost
    [pscustomobject][ordered]@{
        PSTypeName = 'PSProxmox.StorageConfig'
        Name = if ($InputObject.storage) { $InputObject.storage } else { $Name }
        Type = $InputObject.type
        Content = & $splitList $InputObject.content
        Nodes = & $splitList $InputObject.nodes
        Shared = [bool] [int] $InputObject.shared
        Enabled = -not [bool] [int] $InputObject.disable
        Path = $InputObject.path
        Server = $InputObject.server
        Export = $InputObject.export
        Share = $InputObject.share
        VolumeGroup = $InputObject.vgname
        ThinPool = $InputObject.thinpool
        Pool = $InputObject.pool
        Datastore = $InputObject.datastore
        Namespace = $InputObject.namespace
        Monitors = if ($monitors.Count) { $monitors } else { $null }
        Portal = $InputObject.portal
        Target = $InputObject.target
        Config = $InputObject
        Connection = $Connection.Id
    }
}
