function New-ProxmoxVM {
    <#
    .SYNOPSIS
    Creates a Proxmox virtual machine.

    .DESCRIPTION
    Creates a VM from scratch or clones one from a template, similar to Hyper-V's New-VM. Without -VMId, the next free ID is used. When cloning, the template's settings are kept and only the settings you pass are applied. For -OperatingSystem win11, UEFI, the q35 machine type, Secure Boot, and TPM 2.0 are used by default. Returns an object with the VM ID and task, which can be piped to Get-ProxmoxVM.

    .PARAMETER VMId
    ID for the new VM. Defaults to the next free ID in the cluster.

    .PARAMETER Name
    Name of the new VM.

    .PARAMETER Node
    Node to create the VM on. Defaults to the connection's default node.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER TemplateVMId
    ID of a template to clone instead of creating a VM from scratch.

    .PARAMETER FullClone
    With -TemplateVMId, make a full copy instead of a linked clone.

    .PARAMETER ProcessorCount
    Number of CPU cores. Defaults to 1.

    .PARAMETER MemoryMB
    Memory in megabytes. Use only one memory parameter.

    .PARAMETER MemoryGB
    Memory in gigabytes. Use only one memory parameter.

    .PARAMETER MemoryStartupBytes
    Memory in bytes, for example 4GB. Must be a whole number of megabytes. Defaults to 1 GB.

    .PARAMETER Storage
    Storage for the disk, EFI disk, TPM state, and cloud-init drive, and the target storage when cloning.

    .PARAMETER DiskGB
    Size of the first disk in gigabytes. Requires -Storage.

    .PARAMETER DiskSizeBytes
    Size of the first disk in bytes, for example 64GB. Must be a whole number of gigabytes. Requires -Storage. Alias: NewVHDSizeBytes.

    .PARAMETER DiskInterface
    Bus for the first disk: SCSI (default), VirtIOBlock, SATA, or IDE.

    .PARAMETER DiskFormat
    Format of the first disk: Raw, Qcow2, or Vmdk. Defaults to the storage's format.

    .PARAMETER SSD
    Present the first disk to the guest as an SSD.

    .PARAMETER Discard
    Enable discard (TRIM) on the first disk.

    .PARAMETER ScsiController
    SCSI controller type. Defaults to VirtIOScsiSingle.

    .PARAMETER Firmware
    Firmware: SeaBIOS (default) or OVMF (UEFI). With OVMF and -Storage, an EFI disk is added.

    .PARAMETER SecureBoot
    Enroll Secure Boot keys on the EFI disk. Requires -Firmware OVMF and -Storage.

    .PARAMETER TpmVersion
    Add a TPM state disk of this version: v2.0 or v1.2. Requires -Storage.

    .PARAMETER Machine
    Machine type, for example q35.

    .PARAMETER OperatingSystem
    Proxmox guest OS type, for example l26 for Linux or win11 for Windows 11 and Windows Server 2022 or later.

    .PARAMETER Iso
    ISO images to attach as CD/DVD drives, for example local:iso/ubuntu.iso. The VM boots from the first one, then the disk. Only one ISO can be attached when cloning.

    .PARAMETER BootOrder
    Proxmox boot order, for example order=scsi0;ide2. Overrides the boot order set by -Iso.

    .PARAMETER QemuGuestAgent
    Enable the QEMU guest agent, which lets Proxmox read the VM's IP addresses once the agent is installed in the guest.

    .PARAMETER CloudInit
    Add a cloud-init drive.

    .PARAMETER CloudInitStorage
    Storage for the cloud-init drive. Defaults to -Storage, then local-lvm.

    .PARAMETER CloudInitUser
    Default user created by cloud-init.

    .PARAMETER CloudInitPassword
    Password for the cloud-init user.

    .PARAMETER IPAddress
    IP configuration for the first network card through cloud-init: dhcp, or an address in CIDR form such as 10.0.0.5/24.

    .PARAMETER Gateway
    Gateway for a static -IPAddress.

    .PARAMETER NameServer
    DNS servers set by cloud-init.

    .PARAMETER SearchDomain
    DNS search domain set by cloud-init.

    .PARAMETER SshPublicKey
    SSH public keys added by cloud-init.

    .PARAMETER Bridge
    Bridge for the first network card. Defaults to vmbr0. Alias: SwitchName.

    .PARAMETER NetworkModel
    Network card model for net0: VirtIO (default), E1000, E1000E, RTL8139, or VMXNET3.

    .PARAMETER VlanId
    VLAN tag for the network card.

    .PARAMETER MacAddress
    Fixed MAC address. If omitted, Proxmox generates one.

    .PARAMETER Firewall
    Enable the Proxmox firewall on the network card.

    .PARAMETER Mtu
    MTU of the network card.

    .PARAMETER RateLimitMbps
    Bandwidth limit of the network card, in megabytes per second.

    .PARAMETER Trunks
    VLAN IDs allowed on the network card when it is used as a trunk port.

    .PARAMETER LinkDown
    Create the network card disconnected.

    .PARAMETER NetworkAdapter
    Hashtables describing several network cards, one per card. Keys: Model, Bridge, VlanId, MacAddress, Firewall, Mtu, RateLimitMbps, Trunks, LinkDown.

    .PARAMETER Description
    Notes for the VM. Alias: Notes.

    .PARAMETER Tag
    Proxmox tags for the VM.

    .PARAMETER Start
    Start the VM after creating it.

    .PARAMETER Wait
    Wait for the create, clone, and start tasks to finish.

    .PARAMETER TimeoutSeconds
    Maximum time to wait when -Wait is used. Defaults to 600 seconds.

    .EXAMPLE
    New-ProxmoxVM -Name web01 -ProcessorCount 2 -MemoryStartupBytes 4GB -Storage local-lvm -NewVHDSizeBytes 32GB -Iso local:iso/ubuntu-24.04.iso -QemuGuestAgent -Wait

    Creates a Linux VM that boots from an installer ISO.

    .EXAMPLE
    New-ProxmoxVM -Name win01 -ProcessorCount 4 -MemoryStartupBytes 8GB -Storage local-lvm -NewVHDSizeBytes 80GB -OperatingSystem win11 -Iso local:iso/win11.iso, local:iso/virtio-win.iso -Wait

    Creates a Windows 11 VM with UEFI, Secure Boot, and TPM 2.0, and attaches the Windows and VirtIO driver ISOs.

    .EXAMPLE
    New-ProxmoxVM -TemplateVMId 9000 -Name app01 -Storage local-lvm -FullClone -CloudInit -IPAddress dhcp -Start -Wait | Get-ProxmoxVM

    Clones a template, configures cloud-init, starts the VM, and returns it.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess, DefaultParameterSetName = 'Create')]
    param(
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

        [ValidateRange(1MB, 4TB)]
        [long] $MemoryStartupBytes,

        [string] $Storage,

        [Parameter(ParameterSetName = 'Create')]
        [ValidateRange(1, 65536)]
        [int] $DiskGB,

        [Parameter(ParameterSetName = 'Create')]
        [Alias('NewVHDSizeBytes')]
        [ValidateRange(1GB, 64TB)]
        [long] $DiskSizeBytes,

        [Parameter(ParameterSetName = 'Create')]
        [ValidateSet('SCSI', 'VirtIOBlock', 'SATA', 'IDE')]
        [string] $DiskInterface = 'SCSI',

        [Parameter(ParameterSetName = 'Create')]
        [ValidateSet('Raw', 'Qcow2', 'Vmdk')]
        [string] $DiskFormat,

        [Parameter(ParameterSetName = 'Create')]
        [switch] $SSD,

        [Parameter(ParameterSetName = 'Create')]
        [switch] $Discard,

        [ValidateSet('VirtIOScsiSingle', 'VirtIOScsiPci', 'LSILogic', 'LSILogicSAS', 'MegaSAS', 'PVScsi')]
        [string] $ScsiController = 'VirtIOScsiSingle',

        [ValidateSet('SeaBIOS', 'OVMF')]
        [string] $Firmware = 'SeaBIOS',

        [Parameter(ParameterSetName = 'Create')]
        [switch] $SecureBoot,

        [Parameter(ParameterSetName = 'Create')]
        [ValidateSet('v2.0', 'v1.2')]
        [string] $TpmVersion,

        [string] $Machine,

        [string] $OperatingSystem,

        [string[]] $Iso,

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

        [Alias('SwitchName')]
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

        [Alias('Notes')]
        [string] $Description,

        [string[]] $Tag,

        [switch] $Start,

        [switch] $Wait,

        [int] $TimeoutSeconds = 600
    )

    $memoryParameters = @('MemoryMB', 'MemoryGB', 'MemoryStartupBytes' | Where-Object { $PSBoundParameters.ContainsKey($_) })
    if ($memoryParameters.Count -gt 1) {
        throw "Specify only one of -MemoryStartupBytes, -MemoryMB, or -MemoryGB."
    }
    if ($PSBoundParameters.ContainsKey('DiskGB') -and $PSBoundParameters.ContainsKey('DiskSizeBytes')) {
        throw 'Specify only one of -DiskSizeBytes or -DiskGB.'
    }

    $diskSizeGB = if ($PSBoundParameters.ContainsKey('DiskSizeBytes')) {
        if ($DiskSizeBytes % 1GB -ne 0) {
            throw '-DiskSizeBytes must be a whole number of gigabytes, for example 64GB.'
        }
        [int] ($DiskSizeBytes / 1GB)
    }
    else {
        $DiskGB
    }

    if ($diskSizeGB -and -not $Storage) {
        throw '-Storage is required when a disk size is supplied.'
    }

    # Windows 11 requires UEFI, Secure Boot, and TPM 2.0; default to them unless chosen explicitly.
    if ($PSCmdlet.ParameterSetName -eq 'Create' -and $OperatingSystem -eq 'win11') {
        if (-not $PSBoundParameters.ContainsKey('Firmware')) { $Firmware = 'OVMF' }
        if (-not $PSBoundParameters.ContainsKey('Machine')) { $Machine = 'q35' }
        if ($Storage) {
            if (-not $PSBoundParameters.ContainsKey('SecureBoot')) { $SecureBoot = [switch] $true }
            if (-not $PSBoundParameters.ContainsKey('TpmVersion')) { $TpmVersion = 'v2.0' }
        }
        elseif (-not ($PSBoundParameters.ContainsKey('SecureBoot') -or $PSBoundParameters.ContainsKey('TpmVersion'))) {
            Write-Warning 'Windows 11 needs Secure Boot and a TPM. Pass -Storage so PSProxmox can add the EFI and TPM state disks.'
        }
    }

    if ($SecureBoot -and $Firmware -ne 'OVMF') {
        throw '-SecureBoot requires -Firmware OVMF.'
    }
    if (($SecureBoot -or $TpmVersion) -and -not $Storage) {
        throw '-Storage is required for -SecureBoot and -TpmVersion, which add small disks for UEFI and TPM state.'
    }
    if ($PSCmdlet.ParameterSetName -eq 'Clone' -and @($Iso).Count -gt 1) {
        throw 'Only one -Iso can be attached when cloning from a template.'
    }

    $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
    $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection

    if (-not $PSBoundParameters.ContainsKey('VMId') -or $VMId -le 0) {
        $VMId = Get-ProxmoxNextVMId -Connection $resolvedConnection
    }
    elseif (-not (Test-ProxmoxVMIdAvailable -Connection $resolvedConnection -VMId $VMId)) {
        throw "VMId $VMId is already in use."
    }

    # A clone keeps the template's settings; only settings passed explicitly are applied to it.
    $isClone = $PSCmdlet.ParameterSetName -eq 'Clone'
    $bound = $PSBoundParameters
    $shouldApply = {
        param([string[]] $ParameterNames)
        if (-not $isClone) { return $true }
        foreach ($parameterName in $ParameterNames) {
            if ($bound.ContainsKey($parameterName)) { return $true }
        }
        $false
    }

    $body = @{
        vmid = $VMId
        name = $Name
        start = [bool]$Start
    }

    if (& $shouldApply 'ProcessorCount') {
        $body.cores = $ProcessorCount
    }
    if (& $shouldApply $memoryParameters) {
        $body.memory = if ($MemoryStartupBytes) {
            ConvertTo-ProxmoxMegabyte -Bytes $MemoryStartupBytes -ParameterName MemoryStartupBytes
        }
        elseif ($MemoryMB) { $MemoryMB }
        elseif ($MemoryGB) { $MemoryGB * 1024 }
        else { 1024 }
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

    Add-ProxmoxVMConfigParameter -Body $body -Parameters @{
        scsihw = if (& $shouldApply 'ScsiController') { $scsiMap[$ScsiController] } else { $null }
        bios = if (& $shouldApply 'Firmware') { $firmwareMap[$Firmware] } else { $null }
        machine = $Machine
        ostype = $OperatingSystem
        boot = $BootOrder
        agent = if ($QemuGuestAgent) { 1 } else { $null }
        description = $Description
        tags = if ($Tag) { ($Tag | Where-Object { $_ }) -join ';' } else { $null }
    }

    if ($diskSizeGB) {
        $diskBus = switch ($DiskInterface) {
            'SCSI' { 'scsi0' }
            'VirtIOBlock' { 'virtio0' }
            'SATA' { 'sata0' }
            'IDE' { 'ide0' }
        }
        $diskParameters = @{ Storage = $Storage; SizeGB = $diskSizeGB; SSD = $SSD; Discard = $Discard }
        if ($DiskFormat) { $diskParameters.Format = $DiskFormat }
        $body[$diskBus] = Format-ProxmoxDisk @diskParameters
    }

    # OVMF keeps UEFI settings on an EFI disk; without one they are lost at shutdown.
    if (-not $isClone -and $Firmware -eq 'OVMF' -and $Storage) {
        $body.efidisk0 = "$Storage`:1,efitype=4m" + $(if ($SecureBoot) { ',pre-enrolled-keys=1' } else { '' })
    }
    if ($TpmVersion) {
        $body.tpmstate0 = "$Storage`:1,version=$TpmVersion"
    }

    if ($Iso) {
        # The first ISO goes on ide2, where Proxmox puts install media; others such as VirtIO drivers follow.
        $isoSlots = @('ide2', 'ide0', 'ide1') | Where-Object { -not $body.ContainsKey($_) }
        $isoList = @($Iso | Where-Object { $_ })
        if ($isoList.Count -gt @($isoSlots).Count) {
            throw "Too many ISOs: at most $(@($isoSlots).Count) can be attached with these settings."
        }
        for ($index = 0; $index -lt $isoList.Count; $index++) {
            $body[$isoSlots[$index]] = "$($isoList[$index]),media=cdrom"
        }

        # Boot from the first ISO, then the disk, so the VM boots its installed OS once setup ejects or skips the CD.
        if (-not $BootOrder -and -not $isClone) {
            $body.boot = 'order=' + ((@($isoSlots[0]) + @($diskBus | Where-Object { $_ })) -join ';')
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
        sshkeys = if ($SshPublicKey) { ConvertTo-ProxmoxSshKeyValue -SshPublicKey $SshPublicKey } else { $null }
    }
    if ($CloudInitPassword) {
        $cloudInitParameters.cipassword = ConvertTo-ProxmoxPlainText -SecureString $CloudInitPassword
    }
    if ($IPAddress) {
        $cloudInitParameters.ipconfig0 = if ($Gateway) { "ip=$IPAddress,gw=$Gateway" } else { "ip=$IPAddress" }
    }
    Add-ProxmoxVMConfigParameter -Body $body -Parameters $cloudInitParameters

    $networkParameters = 'Bridge', 'NetworkModel', 'VlanId', 'MacAddress', 'Firewall', 'Mtu', 'RateLimitMbps', 'Trunks', 'LinkDown'
    if ($NetworkAdapter) {
        for ($index = 0; $index -lt $NetworkAdapter.Count; $index++) {
            $adapter = $NetworkAdapter[$index]
            $body["net$index"] = Format-ProxmoxNetworkAdapter @adapter
        }
    }
    elseif (& $shouldApply $networkParameters) {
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
            $configBody = @{}
            foreach ($key in $body.Keys) {
                if ($key -notin 'vmid', 'name', 'start' -and $null -ne $body[$key]) {
                    $configBody[$key] = $body[$key]
                }
            }

            # Proxmox locks the new VM until the clone finishes, so wait before changing or starting it.
            if ($upid -and ($Wait -or $configBody.Count -gt 0 -or $Start)) {
                $task = Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $resolvedNode -UPID $upid -TimeoutSeconds $TimeoutSeconds
            }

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
