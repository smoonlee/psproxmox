function Format-ProxmoxNetworkAdapter {
    [CmdletBinding()]
    param(
        [ValidateSet('VirtIO', 'E1000', 'E1000E', 'RTL8139', 'VMXNET3')]
        [string] $Model = 'VirtIO',

        [string] $Bridge = 'vmbr0',

        [int] $VlanId,

        [string] $MacAddress,

        [switch] $Firewall,

        [int] $Mtu,

        [double] $RateLimitMbps,

        [int[]] $Trunks,

        [switch] $LinkDown
    )

    $modelMap = @{
        VirtIO = 'virtio'
        E1000 = 'e1000'
        E1000E = 'e1000e'
        RTL8139 = 'rtl8139'
        VMXNET3 = 'vmxnet3'
    }

    $parts = @($modelMap[$Model])
    if ($MacAddress) { $parts[0] = "$($parts[0])=$MacAddress" }
    if ($Bridge) { $parts += "bridge=$Bridge" }
    if ($PSBoundParameters.ContainsKey('VlanId')) { $parts += "tag=$VlanId" }
    if ($Firewall) { $parts += 'firewall=1' }
    if ($PSBoundParameters.ContainsKey('Mtu')) { $parts += "mtu=$Mtu" }
    if ($PSBoundParameters.ContainsKey('RateLimitMbps')) { $parts += "rate=$RateLimitMbps" }
    if ($Trunks) { $parts += "trunks=$($Trunks -join ';')" }
    if ($LinkDown) { $parts += 'link_down=1' }

    $parts -join ','
}
