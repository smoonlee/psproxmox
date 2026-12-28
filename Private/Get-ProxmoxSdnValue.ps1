function Get-ProxmoxSdnValue {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object] $Item,

        [Parameter(Mandatory)]
        [string] $Key
    )

    # With pending=1, Proxmox moves new or changed values into a 'pending' object.
    $pending = $Item.PSObject.Properties['pending']
    if ($pending -and $pending.Value -and $null -ne $pending.Value.PSObject.Properties[$Key]) {
        return $pending.Value.$Key
    }
    $property = $Item.PSObject.Properties[$Key]
    if ($property) { $property.Value }
}
