function Set-ProxmoxVM {
    <#
    .SYNOPSIS
    Changes the settings of a Proxmox virtual machine.

    .DESCRIPTION
    Changes CPU, memory, name, notes, start-up behavior, tags, guest agent, cloud-init, CPU type, boot order, firmware, machine type, and OS type settings, similar to Hyper-V's Set-VM, Set-VMProcessor, and Set-VMFirmware. Only the settings you specify change. Proxmox may apply some changes to a running VM only after it restarts; cloud-init changes apply the next time the VM starts.

    .PARAMETER VMId
    ID of the virtual machine. Accepted from the pipeline by property name, so objects from Get-ProxmoxVM and similar commands can be piped in.

    .PARAMETER Node
    Proxmox node the VM is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER ProcessorCount
    Total number of virtual processors. The VM is set to one socket with this many cores.

    .PARAMETER MemoryStartupBytes
    Memory in bytes, for example 8GB.

    .PARAMETER MemoryMinimumBytes
    Minimum memory for ballooning. A value below the configured memory enables dynamic memory.

    .PARAMETER DynamicMemory
    Enable dynamic memory. Requires -MemoryMinimumBytes.

    .PARAMETER StaticMemory
    Disable dynamic memory.

    .PARAMETER NewVMName
    New name for the VM.

    .PARAMETER Notes
    Notes for the VM. Use an empty string to clear them. Alias: Description.

    .PARAMETER AutomaticStartAction
    Start to start the VM when the host starts, or Nothing.

    .PARAMETER Tag
    Proxmox tags, replacing the current ones. Use @() to clear them.

    .PARAMETER QemuGuestAgent
    Enable ($true) or disable ($false) the QEMU guest agent. Takes effect after the VM is shut down and started from Proxmox.

    .PARAMETER CloudInitUser
    Default user created by cloud-init. Use an empty string to clear it.

    .PARAMETER CloudInitPassword
    Password for the cloud-init user.

    .PARAMETER IPAddress
    IP configuration for the first network card through cloud-init: dhcp, or an address in CIDR form such as 10.0.0.5/24. Use an empty string to clear it.

    .PARAMETER Gateway
    Gateway for a static -IPAddress. Requires -IPAddress.

    .PARAMETER NameServer
    DNS servers set by cloud-init. Use @() to clear them.

    .PARAMETER SearchDomain
    DNS search domain set by cloud-init. Use an empty string to clear it.

    .PARAMETER SshPublicKey
    SSH public keys added by cloud-init, replacing the current ones. Use @() to clear them.

    .PARAMETER CpuType
    CPU type presented to the guest, for example host for best performance, or x86-64-v2-AES for live migration between different CPUs.

    .PARAMETER BootOrder
    Devices to boot from, in order, for example scsi0, ide2, net0. Use @() to return to the default.

    .PARAMETER Firmware
    Firmware: SeaBIOS or OVMF (UEFI). Switching to OVMF adds an EFI disk on -Storage if the VM has none.

    .PARAMETER Storage
    Storage for the EFI disk added when switching to -Firmware OVMF.

    .PARAMETER Machine
    Machine type, for example q35 or pc. Use an empty string to return to the default.

    .PARAMETER OperatingSystem
    Proxmox guest OS type, for example l26, win11, or win10.

    .PARAMETER PassThru
    Return the updated VM.

    .EXAMPLE
    Set-ProxmoxVM -VMId 101 -ProcessorCount 4 -MemoryStartupBytes 8GB

    Gives VM 101 four processors and 8 GB of memory.

    .EXAMPLE
    Set-ProxmoxVM -VMId 101 -DynamicMemory -MemoryMinimumBytes 2GB -PassThru

    Enables ballooning down to 2 GB and returns the VM.

    .EXAMPLE
    Get-ProxmoxVM web* | Set-ProxmoxVM -AutomaticStartAction Start -Tag web

    Makes all web VMs start with the host and tags them.

    .EXAMPLE
    Set-ProxmoxVM -VMId 101 -IPAddress 10.0.0.5/24 -Gateway 10.0.0.1 -SshPublicKey (Get-Content ~/.ssh/id_ed25519.pub)
    Changes the cloud-init network and SSH key of VM 101; they apply at its next start.

    Set-ProxmoxVM -VMId 101 -CpuType host -BootOrder scsi0, ide2 -Firmware OVMF -Storage local-lvm Uses the host CPU type, boots from scsi0 then ide2, and switches VM 101 to UEFI with an EFI disk on local-lvm.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('PSProxmox.VM')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [ValidateRange(1, 1024)]
        [int] $ProcessorCount,

        [ValidateRange(1MB, 4TB)]
        [long] $MemoryStartupBytes,

        [ValidateRange(1MB, 4TB)]
        [long] $MemoryMinimumBytes,

        [switch] $DynamicMemory,

        [switch] $StaticMemory,

        [ValidateNotNullOrEmpty()]
        [string] $NewVMName,

        [Alias('Description')]
        [AllowEmptyString()]
        [string] $Notes,

        [ValidateSet('Nothing', 'Start')]
        [string] $AutomaticStartAction,

        [AllowEmptyCollection()]
        [string[]] $Tag,

        [bool] $QemuGuestAgent,

        [AllowEmptyString()]
        [string] $CloudInitUser,

        [securestring] $CloudInitPassword,

        [AllowEmptyString()]
        [string] $IPAddress,

        [string] $Gateway,

        [AllowEmptyCollection()]
        [string[]] $NameServer,

        [AllowEmptyString()]
        [string] $SearchDomain,

        [AllowEmptyCollection()]
        [string[]] $SshPublicKey,

        [ValidateNotNullOrEmpty()]
        [string] $CpuType,

        [AllowEmptyCollection()]
        [string[]] $BootOrder,

        [ValidateSet('SeaBIOS', 'OVMF')]
        [string] $Firmware,

        [string] $Storage,

        [AllowEmptyString()]
        [string] $Machine,

        [ValidateNotNullOrEmpty()]
        [string] $OperatingSystem,

        [switch] $PassThru
    )

    process {
        if ($DynamicMemory -and $StaticMemory) {
            throw '-DynamicMemory and -StaticMemory cannot be used together.'
        }
        if ($StaticMemory -and $PSBoundParameters.ContainsKey('MemoryMinimumBytes')) {
            throw '-MemoryMinimumBytes cannot be used with -StaticMemory.'
        }
        if ($DynamicMemory -and -not $PSBoundParameters.ContainsKey('MemoryMinimumBytes')) {
            throw '-DynamicMemory requires -MemoryMinimumBytes, because Proxmox needs an explicit memory floor for ballooning.'
        }
        if ($PSBoundParameters.ContainsKey('MemoryMinimumBytes') -and $PSBoundParameters.ContainsKey('MemoryStartupBytes') -and $MemoryMinimumBytes -gt $MemoryStartupBytes) {
            throw '-MemoryMinimumBytes cannot be greater than -MemoryStartupBytes.'
        }
        if ($Gateway -and -not $IPAddress) {
            throw '-Gateway requires -IPAddress, because Proxmox stores them together.'
        }

        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection

        $body = @{}
        $delete = [System.Collections.Generic.List[string]]::new()

        if ($PSBoundParameters.ContainsKey('ProcessorCount')) {
            # ProcessorCount is the total vCPU count, as in Hyper-V, so use a single socket.
            $body.cores = $ProcessorCount
            $body.sockets = 1
        }
        if ($PSBoundParameters.ContainsKey('MemoryStartupBytes')) {
            $body.memory = ConvertTo-ProxmoxMegabyte -Bytes $MemoryStartupBytes -ParameterName MemoryStartupBytes
        }
        if ($PSBoundParameters.ContainsKey('MemoryMinimumBytes')) {
            $body.balloon = ConvertTo-ProxmoxMegabyte -Bytes $MemoryMinimumBytes -ParameterName MemoryMinimumBytes
        }
        if ($StaticMemory) {
            $delete.Add('balloon')
        }
        if ($PSBoundParameters.ContainsKey('NewVMName')) {
            $body.name = $NewVMName
        }
        if ($PSBoundParameters.ContainsKey('Notes')) {
            if ($Notes) { $body.description = $Notes } else { $delete.Add('description') }
        }
        if ($PSBoundParameters.ContainsKey('AutomaticStartAction')) {
            $body.onboot = $AutomaticStartAction -eq 'Start'
        }
        if ($PSBoundParameters.ContainsKey('Tag')) {
            $tags = @($Tag | Where-Object { $_ })
            if ($tags.Count) { $body.tags = $tags -join ';' } else { $delete.Add('tags') }
        }
        if ($PSBoundParameters.ContainsKey('QemuGuestAgent')) {
            # Takes effect the next time the VM is started from Proxmox.
            $body.agent = $QemuGuestAgent
        }

        # Cloud-init settings apply the next time the VM starts. Empty values clear them.
        $cloudInitSettings = @{
            CloudInitUser = 'ciuser'
            SearchDomain = 'searchdomain'
        }
        foreach ($parameterName in $cloudInitSettings.Keys) {
            if ($PSBoundParameters.ContainsKey($parameterName)) {
                $value = $PSBoundParameters[$parameterName]
                if ($value) { $body[$cloudInitSettings[$parameterName]] = $value } else { $delete.Add($cloudInitSettings[$parameterName]) }
            }
        }
        if ($PSBoundParameters.ContainsKey('CloudInitPassword')) {
            $body.cipassword = ConvertTo-ProxmoxPlainText -SecureString $CloudInitPassword
        }
        if ($PSBoundParameters.ContainsKey('IPAddress')) {
            if ($IPAddress) {
                $body.ipconfig0 = if ($Gateway) { "ip=$IPAddress,gw=$Gateway" } else { "ip=$IPAddress" }
            }
            else {
                $delete.Add('ipconfig0')
            }
        }
        if ($PSBoundParameters.ContainsKey('NameServer')) {
            $servers = @($NameServer | Where-Object { $_ })
            if ($servers.Count) { $body.nameserver = $servers -join ' ' } else { $delete.Add('nameserver') }
        }
        if ($PSBoundParameters.ContainsKey('SshPublicKey')) {
            $keys = @($SshPublicKey | Where-Object { $_ })
            if ($keys.Count) { $body.sshkeys = ConvertTo-ProxmoxSshKeyValue -SshPublicKey $keys } else { $delete.Add('sshkeys') }
        }
        if ($PSBoundParameters.ContainsKey('CpuType')) {
            $body.cpu = $CpuType
        }
        if ($PSBoundParameters.ContainsKey('BootOrder')) {
            $devices = @($BootOrder | Where-Object { $_ })
            if ($devices.Count) { $body.boot = 'order=' + ($devices -join ';') } else { $delete.Add('boot') }
        }
        if ($PSBoundParameters.ContainsKey('Machine')) {
            if ($Machine) { $body.machine = $Machine } else { $delete.Add('machine') }
        }
        if ($PSBoundParameters.ContainsKey('OperatingSystem')) {
            $body.ostype = $OperatingSystem
        }
        if ($PSBoundParameters.ContainsKey('Firmware')) {
            $body.bios = $Firmware.ToLowerInvariant()
            if ($Firmware -eq 'OVMF') {
                # UEFI keeps its settings on an EFI disk; add one if the VM doesn't have it yet.
                $current = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/nodes/$resolvedNode/qemu/$VMId/config"
                if (-not $current.PSObject.Properties['efidisk0']) {
                    if ($Storage) {
                        $body.efidisk0 = "$Storage`:1,efitype=4m"
                    }
                    else {
                        Write-Warning "VM $VMId has no EFI disk, so UEFI settings won't be kept across restarts. Pass -Storage to add one."
                    }
                }
            }
        }

        if ($delete.Count) {
            $body.delete = $delete -join ','
        }

        if ($body.Count -eq 0) {
            Write-Verbose "No settings were specified for VM $VMId; nothing to change."
        }
        elseif ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId", "Set Proxmox VM ($(@($body.Keys | Sort-Object) -join ', '))")) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Put -Path "/nodes/$resolvedNode/qemu/$VMId/config" -Body $body | Out-Null
        }

        if ($PassThru) {
            Get-ProxmoxVM -VMId $VMId -Node $resolvedNode -Connection $resolvedConnection
        }
    }
}
