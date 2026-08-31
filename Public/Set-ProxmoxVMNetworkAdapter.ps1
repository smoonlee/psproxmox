function Set-ProxmoxVMNetworkAdapter {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [string] $Node,

        [object] $Connection,

        [ValidateRange(0, 31)]
        [int] $Index = 0,

        [string] $Bridge = 'vmbr0',

        [ValidateSet('VirtIO', 'E1000', 'E1000E', 'RTL8139', 'VMXNET3')]
        [string] $Model = 'VirtIO',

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
        $adapterParameters = @{
            Model = $Model
            Bridge = $Bridge
            Firewall = $Firewall
            LinkDown = $LinkDown
        }
        foreach ($parameterName in 'VlanId', 'MacAddress', 'Mtu', 'RateLimitMbps', 'Trunks') {
            if ($PSBoundParameters.ContainsKey($parameterName)) {
                $adapterParameters[$parameterName] = $PSBoundParameters[$parameterName]
            }
        }

        $body = @{ "net$Index" = Format-ProxmoxNetworkAdapter @adapterParameters }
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
