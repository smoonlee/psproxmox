function ConvertTo-ProxmoxSdnVnet {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object] $Vnet,

        [Parameter(Mandatory)]
        [object] $Connection
    )

    $tag = Get-ProxmoxSdnValue -Item $Vnet -Key 'tag'

    [pscustomobject][ordered]@{
        PSTypeName = 'PSProxmox.SdnVnet'
        Name = $Vnet.vnet
        Zone = Get-ProxmoxSdnValue -Item $Vnet -Key 'zone'
        Tag = if ("$tag" -ne '') { [int] $tag } else { $null }
        Alias = Get-ProxmoxSdnValue -Item $Vnet -Key 'alias'
        VlanAware = "$(Get-ProxmoxSdnValue -Item $Vnet -Key 'vlanaware')" -eq '1'
        IsolatePorts = "$(Get-ProxmoxSdnValue -Item $Vnet -Key 'isolate-ports')" -eq '1'
        PendingState = $Vnet.state
        Pending = $Vnet.pending
        Connection = $Connection.Id
    }
}
