function New-ProxmoxVM {
    [CmdletBinding(SupportsShouldProcess, DefaultParameterSetName = 'Create')]
    param(
        [Parameter(ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [Parameter(Mandatory)]
        [string] $Name,

        [string] $Node,

        [object] $Connection,

        [Parameter(ParameterSetName = 'Clone', Mandatory)]
        [int] $TemplateVMId,

        [Parameter(ParameterSetName = 'Clone')]
        [switch] $FullClone,

        [ValidateRange(1, 1024)]
        [int] $ProcessorCount = 1,

        [ValidateRange(1, 4194304)]
        [int] $MemoryMB,

        [ValidateRange(1, 4096)]
        [int] $MemoryGB,

        [string] $Storage,

        [ValidateRange(1, 65536)]
        [int] $DiskGB,

        [ValidateSet('SCSI', 'VirtIOBlock', 'SATA', 'IDE')]
        [string] $DiskInterface = 'SCSI',

        [ValidateSet('Raw', 'Qcow2', 'Vmdk')]
        [string] $DiskFormat,

        [switch] $SSD,

        [switch] $Discard,

        [ValidateSet('VirtIOScsiSingle', 'VirtIOScsiPci', 'LSILogic', 'LSILogicSAS', 'MegaSAS', 'PVScsi')]
        [string] $ScsiController = 'VirtIOScsiSingle',

        [ValidateSet('SeaBIOS', 'OVMF')]
        [string] $Firmware = 'SeaBIOS',

        [string] $Machine,

        [string] $OperatingSystem,

        [string] $Iso,

        [string] $BootOrder,

        [switch] $QemuGuestAgent,

        [switch] $CloudInit,

        [string] $CloudInitStorage,

        [string] $CloudInitUser,

        [securestring] $CloudInitPassword,

        [string] $IPAddress,

        [string] $Gateway,

        [string[]] $NameServer,

        [string] $SearchDomain,

        [string[]] $SshPublicKey,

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
    elseif (-not (Test-ProxmoxVMIdAvailable -Connection $resolvedConnection -VMId $VMId)) {
        throw "VMId $VMId is already in use."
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

    $scsiMap = @{
        VirtIOScsiSingle = 'virtio-scsi-single'
        VirtIOScsiPci = 'virtio-scsi-pci'
        LSILogic = 'lsi'
        LSILogicSAS = 'lsi53c810'
        MegaSAS = 'megasas'
        PVScsi = 'pvscsi'
    }
    $firmwareMap = @{
        SeaBIOS = 'seabios'
        OVMF = 'ovmf'
    }

    Add-ProxmoxVMConfigParameters -Body $body -Parameters @{
        scsihw = $scsiMap[$ScsiController]
        bios = $firmwareMap[$Firmware]
        machine = $Machine
        ostype = $OperatingSystem
        boot = $BootOrder
        agent = if ($QemuGuestAgent) { 1 } else { $null }
    }

    if ($DiskGB -and -not $Storage) {
        throw '-Storage is required when -DiskGB is supplied.'
    }

    if ($DiskGB) {
        $diskBus = switch ($DiskInterface) {
            'SCSI' { 'scsi0' }
            'VirtIOBlock' { 'virtio0' }
            'SATA' { 'sata0' }
            'IDE' { 'ide0' }
        }
        $body[$diskBus] = Format-ProxmoxDisk -Storage $Storage -SizeGB $DiskGB -Format $DiskFormat -SSD:$SSD -Discard:$Discard
    }

    if ($Iso) {
        $body.ide2 = "$Iso,media=cdrom"
        if (-not $BootOrder) {
            $body.boot = 'order=ide2'
        }
    }

    if ($CloudInit) {
        $cloudStorage = if ($CloudInitStorage) { $CloudInitStorage } elseif ($Storage) { $Storage } else { 'local-lvm' }
        $body.ide3 = "$cloudStorage`:cloudinit"
    }

    $cloudInitParameters = @{
        ciuser = $CloudInitUser
        nameserver = if ($NameServer) { $NameServer -join ' ' } else { $null }
        searchdomain = $SearchDomain
        sshkeys = if ($SshPublicKey) { $SshPublicKey -join "`n" } else { $null }
    }
    if ($CloudInitPassword) {
        $cloudInitParameters.cipassword = ConvertTo-ProxmoxPlainText -SecureString $CloudInitPassword
    }
    if ($IPAddress) {
        $cloudInitParameters.ipconfig0 = if ($Gateway) { "ip=$IPAddress,gw=$Gateway" } else { "ip=$IPAddress" }
    }
    Add-ProxmoxVMConfigParameters -Body $body -Parameters $cloudInitParameters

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
        if ($PSCmdlet.ParameterSetName -eq 'Clone') {
            $cloneBody = @{
                newid = $VMId
                name = $Name
                full = [bool]$FullClone
                storage = $Storage
            }
            $upid = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path "/nodes/$resolvedNode/qemu/$TemplateVMId/clone" -Body $cloneBody
            if ($Wait -and $upid) {
                $task = Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $resolvedNode -UPID $upid -TimeoutSeconds $TimeoutSeconds
            }

            $configBody = $body.Clone()
            $configBody.Remove('vmid')
            $configBody.Remove('name')
            $configBody.Remove('start')
            if ($configBody.Count -gt 0) {
                $configUpid = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Put -Path "/nodes/$resolvedNode/qemu/$VMId/config" -Body $configBody
                if ($Wait -and $configUpid) {
                    $task = Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $resolvedNode -UPID $configUpid -TimeoutSeconds $TimeoutSeconds
                }
            }

            if ($Start) {
                $startUpid = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path "/nodes/$resolvedNode/qemu/$VMId/status/start"
                if ($Wait -and $startUpid) {
                    $task = Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $resolvedNode -UPID $startUpid -TimeoutSeconds $TimeoutSeconds
                }
            }
        }
        else {
            $upid = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path "/nodes/$resolvedNode/qemu" -Body $body
            if ($Wait -and $upid) {
                $task = Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $resolvedNode -UPID $upid -TimeoutSeconds $TimeoutSeconds
            }
        }

        $result = [pscustomobject]@{
            PSTypeName = 'PSProxmox.VMCreateResult'
            VMId = $VMId
            Name = $Name
            Node = $resolvedNode
            UPID = $upid
            TemplateVMId = if ($PSCmdlet.ParameterSetName -eq 'Clone') { $TemplateVMId } else { $null }
            Connection = $resolvedConnection.Id
        }

        if ($Wait -and $task) {
            $result | Add-Member -NotePropertyName Task -NotePropertyValue $task
        }

        $result
    }
}
