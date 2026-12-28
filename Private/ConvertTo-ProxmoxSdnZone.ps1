function ConvertTo-ProxmoxSdnZone {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object] $Zone,

        [Parameter(Mandatory)]
        [object] $Connection
    )

    $typeNames = @{ simple = 'Simple'; vlan = 'Vlan'; qinq = 'Qinq'; vxlan = 'Vxlan'; evpn = 'Evpn'; faucet = 'Faucet' }
    $type = "$(Get-ProxmoxSdnValue -Item $Zone -Key 'type')"
    $mtu = Get-ProxmoxSdnValue -Item $Zone -Key 'mtu'
    $tag = Get-ProxmoxSdnValue -Item $Zone -Key 'tag'
    $nodes = "$(Get-ProxmoxSdnValue -Item $Zone -Key 'nodes')"
    $peers = "$(Get-ProxmoxSdnValue -Item $Zone -Key 'peers')"

    [pscustomobject][ordered]@{
        PSTypeName = 'PSProxmox.SdnZone'
        Name = $Zone.zone
        Type = if ($typeNames.ContainsKey($type)) { $typeNames[$type] } else { $type }
        Bridge = Get-ProxmoxSdnValue -Item $Zone -Key 'bridge'
        Tag = if ("$tag" -ne '') { [int] $tag } else { $null }
        Mtu = if ("$mtu" -ne '') { [int] $mtu } else { $null }
        Nodes = [string[]] @($nodes -split '[,;\s]+' | Where-Object { $_ })
        Peers = [string[]] @($peers -split '[,;\s]+' | Where-Object { $_ })
        Controller = Get-ProxmoxSdnValue -Item $Zone -Key 'controller'
        Ipam = Get-ProxmoxSdnValue -Item $Zone -Key 'ipam'
        PendingState = $Zone.state
        Pending = $Zone.pending
        Connection = $Connection.Id
    }
}
