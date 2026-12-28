function Set-ProxmoxVMNetworkAdapter {
    <#
    .SYNOPSIS
    Changes the settings of a Proxmox VM network card.

    .DESCRIPTION
    Changes the network card in the slot given by -Index. Only the settings you pass change; the MAC address and any options PSProxmox doesn't manage, such as queues, are kept.

    .PARAMETER VMId
    ID of the virtual machine. Accepted from the pipeline by property name, so objects from Get-ProxmoxVM and similar commands can be piped in.

    .PARAMETER Node
    Proxmox node the VM is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Index
    Slot of the network card to change, from 0 (net0) to 31 (net31). Defaults to 0.

    .PARAMETER Bridge
    Bridge to connect the card to, for example vmbr1. Alias: SwitchName.

    .PARAMETER Model
    Network card model: VirtIO, E1000, E1000E, RTL8139, or VMXNET3.

    .PARAMETER VlanId
    VLAN tag. Use 0 to remove it.

    .PARAMETER MacAddress
    New MAC address. By default the current one is kept.

    .PARAMETER Firewall
    Enable the Proxmox firewall on the card; -Firewall:$false disables it.

    .PARAMETER Mtu
    MTU of the card. Use 0 to return to the default.

    .PARAMETER RateLimitMbps
    Bandwidth limit in megabytes per second. Use 0 to remove it.

    .PARAMETER Trunks
    VLAN IDs allowed on a trunk port. Use @() to remove them.

    .PARAMETER LinkDown
    Disconnect the card; -LinkDown:$false reconnects it.

    .PARAMETER Wait
    Wait for the Proxmox task to finish and return its final status, instead of returning the task ID (UPID) straight away.

    .PARAMETER TimeoutSeconds
    Maximum time to wait when -Wait is used. Defaults to 600 seconds.

    .EXAMPLE
    Set-ProxmoxVMNetworkAdapter -VMId 101 -Index 0 -Firewall

    Enables the firewall on net0, keeping everything else.

    .EXAMPLE
    Set-ProxmoxVMNetworkAdapter -VMId 101 -Index 1 -VlanId 30

    Moves net1 to VLAN 30.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [ValidateRange(0, 31)]
        [int] $Index = 0,

        [Alias('SwitchName')]
        [string] $Bridge,

        [ValidateSet('VirtIO', 'E1000', 'E1000E', 'RTL8139', 'VMXNET3')]
        [string] $Model,

        [int] $VlanId,

        [string] $MacAddress,

        [switch] $Firewall,

        [int] $Mtu,

        [double] $RateLimitMbps,

        [int[]] $Trunks,

        [switch] $LinkDown,

        [switch] $Wait,

        [int] $TimeoutSeconds = 600
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        $key = "net$Index"
        $config = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/nodes/$resolvedNode/qemu/$VMId/config"
        if (-not $config.PSObject.Properties[$key]) {
            throw "VM $VMId has no network adapter $key. Use Add-ProxmoxVMNetworkAdapter to add one."
        }

        # Start from the adapter's current settings, so only what you pass changes and the MAC address is kept.
        $current = ConvertFrom-ProxmoxNetworkAdapter -Name $key -Value $config.$key
        $modelNames = @{ virtio = 'VirtIO'; e1000 = 'E1000'; e1000e = 'E1000E'; rtl8139 = 'RTL8139'; vmxnet3 = 'VMXNET3' }
        $adapterParameters = @{
            Model = if ($PSBoundParameters.ContainsKey('Model')) { $Model } elseif ($modelNames[$current.Model]) { $modelNames[$current.Model] } else { 'VirtIO' }
            Bridge = if ($PSBoundParameters.ContainsKey('Bridge')) { $Bridge } else { $current.Bridge }
            Firewall = if ($PSBoundParameters.ContainsKey('Firewall')) { [bool] $Firewall } else { $current.Firewall }
            LinkDown = if ($PSBoundParameters.ContainsKey('LinkDown')) { [bool] $LinkDown } else { $current.LinkDown }
        }
        $macAddress = if ($PSBoundParameters.ContainsKey('MacAddress')) { $MacAddress } else { $current.MacAddress }
        if ($macAddress) { $adapterParameters.MacAddress = $macAddress }
        # 0 (or an empty list for -Trunks) removes the setting.
        $vlan = if ($PSBoundParameters.ContainsKey('VlanId')) { $VlanId } else { $current.VlanId }
        if ($vlan) { $adapterParameters.VlanId = $vlan }
        $mtu = if ($PSBoundParameters.ContainsKey('Mtu')) { $Mtu } else { $current.Mtu }
        if ($mtu) { $adapterParameters.Mtu = $mtu }
        $rate = if ($PSBoundParameters.ContainsKey('RateLimitMbps')) { $RateLimitMbps } else { $current.RateLimitMbps }
        if ($rate) { $adapterParameters.RateLimitMbps = $rate }
        $trunkList = if ($PSBoundParameters.ContainsKey('Trunks')) { $Trunks } else { $current.Trunks }
        if ($trunkList) { $adapterParameters.Trunks = $trunkList }

        # Keep options PSProxmox doesn't manage, such as queues.
        $managed = 'bridge', 'tag', 'firewall', 'mtu', 'rate', 'trunks', 'link_down'
        $extra = @(($current.Raw -split ',') | Select-Object -Skip 1 | Where-Object { ($_ -split '=', 2)[0] -notin $managed })
        $value = Format-ProxmoxNetworkAdapter @adapterParameters
        if ($extra) { $value = (@($value) + $extra) -join ',' }

        $body = @{ $key = $value }
        if ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId/net$Index", 'Set Proxmox VM network adapter')) {
            $upid = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Put -Path "/nodes/$resolvedNode/qemu/$VMId/config" -Body $body
            if ($Wait -and $upid) {
                Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $resolvedNode -UPID $upid -TimeoutSeconds $TimeoutSeconds
            }
            else {
                $upid
            }
        }
    }
}
