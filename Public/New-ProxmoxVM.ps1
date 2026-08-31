function New-ProxmoxVM {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [Parameter(Mandatory)]
        [string] $Name,

        [string] $Node,

        [object] $Connection,

        [ValidateRange(1, 1024)]
        [int] $ProcessorCount = 1,

        [ValidateRange(1, 4194304)]
        [int] $MemoryMB,

        [ValidateRange(1, 4096)]
        [int] $MemoryGB,

        [string] $Bridge = 'vmbr0',

        [ValidateSet('VirtIO', 'E1000', 'E1000E', 'RTL8139', 'VMXNET3')]
        [string] $NetworkModel = 'VirtIO',

        [int] $VlanId,

        [string] $MacAddress,

        [switch] $Firewall,

        [int] $Mtu,

        [double] $RateLimitMbps,

        [int[]] $Trunks,

        [switch] $LinkDown,

        [hashtable[]] $NetworkAdapter,

        [string] $Description,

        [switch] $Start,

        [switch] $Wait,

        [int] $TimeoutSeconds = 600
    )

    $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
    $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection

    if (-not $PSBoundParameters.ContainsKey('VMId') -or $VMId -le 0) {
        $VMId = Get-ProxmoxNextVMId -Connection $resolvedConnection
    }

    $memory = if ($MemoryMB) { $MemoryMB } elseif ($MemoryGB) { $MemoryGB * 1024 } else { 1024 }

    $body = @{
        vmid = $VMId
        name = $Name
        cores = $ProcessorCount
        memory = $memory
        description = $Description
        start = [bool]$Start
    }

    if ($NetworkAdapter) {
        for ($index = 0; $index -lt $NetworkAdapter.Count; $index++) {
            $adapter = $NetworkAdapter[$index]
            $body["net$index"] = Format-ProxmoxNetworkAdapter @adapter
        }
    }
    else {
        $adapterParameters = @{
            Model = $NetworkModel
            Bridge = $Bridge
            Firewall = $Firewall
            LinkDown = $LinkDown
        }
        foreach ($parameterName in 'VlanId', 'MacAddress', 'Mtu', 'RateLimitMbps', 'Trunks') {
            if ($PSBoundParameters.ContainsKey($parameterName)) {
                $adapterParameters[$parameterName] = $PSBoundParameters[$parameterName]
            }
        }
        $body.net0 = Format-ProxmoxNetworkAdapter @adapterParameters
    }

    if ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId", 'Create Proxmox VM')) {
        $upid = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path "/nodes/$resolvedNode/qemu" -Body $body
        $result = [pscustomobject]@{
            PSTypeName = 'PSProxmox.VMCreateResult'
            VMId = $VMId
            Name = $Name
            Node = $resolvedNode
            UPID = $upid
            Connection = $resolvedConnection.Id
        }

        if ($Wait -and $upid) {
            $result | Add-Member -NotePropertyName Task -NotePropertyValue (Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $resolvedNode -UPID $upid -TimeoutSeconds $TimeoutSeconds)
        }

        $result
    }
}
