function ConvertTo-ProxmoxNetworkInterface {
    [CmdletBinding()]
    [OutputType('PSProxmox.NetworkInterface')]
    param(
        [Parameter(Mandatory)]
        [object] $InputObject,

        [Parameter(Mandatory)]
        [string] $Node,

        [Parameter(Mandatory)]
        [object] $Connection,

        [string] $Name
    )

    $splitList = {
        param($Value)
        if ($null -eq $Value -or "$Value" -eq '') {
            return $null
        }
        [string[]] @("$Value" -split '[,;\s]+' | Where-Object { $_ })
    }
    $toBool = {
        param($Value)
        if ($null -eq $Value -or "$Value" -eq '') { return $null }
        [bool] [int] $Value
    }
    $toCidr = {
        param($Address, $Netmask)
        if (-not $Address) { return $null }
        if (-not $Netmask) { return $Address }
        if ("$Netmask" -match '^\d+$') { return "$Address/$Netmask" }
        # Convert a dotted netmask such as 255.255.255.0 to a prefix length.
        $bits = ([ipaddress] "$Netmask").GetAddressBytes() | ForEach-Object { [Convert]::ToString($_, 2) }
        "$Address/$((($bits -join '') -replace '0', '').Length)"
    }

    $iface = if ($InputObject.iface) { [string] $InputObject.iface } else { $Name }
    $type = [string] $InputObject.type

    $cidr = if ($InputObject.cidr) { $InputObject.cidr } else { & $toCidr $InputObject.address $InputObject.netmask }
    $cidr6 = if ($InputObject.cidr6) { $InputObject.cidr6 } else { & $toCidr $InputObject.address6 $InputObject.netmask6 }

    $vlanId = $null
    $vlanRawDevice = $InputObject.'vlan-raw-device'
    if ($InputObject.'vlan-id') {
        $vlanId = [int] $InputObject.'vlan-id'
    }
    elseif ($InputObject.ovs_tag) {
        $vlanId = [int] $InputObject.ovs_tag
    }
    elseif ($type -eq 'vlan' -and $iface -match '^(?<raw>.+)\.(?<id>\d+)$') {
        $vlanId = [int] $Matches['id']
        if (-not $vlanRawDevice) { $vlanRawDevice = $Matches['raw'] }
    }
    elseif ($type -eq 'vlan' -and $iface -match '^vlan(?<id>\d+)$') {
        $vlanId = [int] $Matches['id']
    }

    $bridgePorts = if ($InputObject.bridge_ports) { $InputObject.bridge_ports } else { $InputObject.ovs_ports }
    $bondSlaves = if ($InputObject.slaves) { $InputObject.slaves } else { $InputObject.ovs_bonds }

    [pscustomobject][ordered]@{
        PSTypeName = 'PSProxmox.NetworkInterface'
        Name = $iface
        Type = $type
        Active = [bool] [int] $InputObject.active
        Autostart = [bool] [int] $InputObject.autostart
        Method = $InputObject.method
        CIDR = $cidr
        Address = $InputObject.address
        Gateway = $InputObject.gateway
        Method6 = $InputObject.method6
        CIDR6 = $cidr6
        Gateway6 = $InputObject.gateway6
        BridgePorts = & $splitList $bridgePorts
        VlanAware = & $toBool $InputObject.bridge_vlan_aware
        VlanId = $vlanId
        VlanRawDevice = $vlanRawDevice
        BondSlaves = & $splitList $bondSlaves
        BondMode = $InputObject.bond_mode
        Mtu = if ($InputObject.mtu) { [int] $InputObject.mtu } else { $null }
        Comment = if ($null -ne $InputObject.comments) { "$($InputObject.comments)".TrimEnd() } else { $null }
        # Proxmox reports pending changes only as a node-wide diff next to the response data, which isn't available here.
        PendingChanges = $null
        Node = $Node
        Connection = $Connection.Id
    }
}
