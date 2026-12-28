BeforeAll {
    Import-Module "$PSScriptRoot/../PSProxmox.psd1" -Force

    $script:connection = [pscustomobject]@{
        PSTypeName = 'PSProxmox.Connection'
        Id = 'test'
        DefaultNode = 'pve01'
    }
}

Describe 'VM power and removal commands' {
    BeforeEach {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { 'UPID:pve01:task' }
        Mock Wait-ProxmoxTaskInternal -ModuleName PSProxmox { [pscustomobject]@{ status = 'stopped'; exitstatus = 'OK' } }
    }

    It '<Command> sends <ExpectedMethod> to <ExpectedPath>' -ForEach @(
        @{ Command = 'Start-ProxmoxVM'; Extra = @{}; ExpectedMethod = 'Post'; ExpectedPath = '/nodes/pve01/qemu/101/status/start' }
        @{ Command = 'Suspend-ProxmoxVM'; Extra = @{}; ExpectedMethod = 'Post'; ExpectedPath = '/nodes/pve01/qemu/101/status/suspend' }
        @{ Command = 'Resume-ProxmoxVM'; Extra = @{}; ExpectedMethod = 'Post'; ExpectedPath = '/nodes/pve01/qemu/101/status/resume' }
        @{ Command = 'Stop-ProxmoxVM'; Extra = @{}; ExpectedMethod = 'Post'; ExpectedPath = '/nodes/pve01/qemu/101/status/stop' }
        @{ Command = 'Stop-ProxmoxVM'; Extra = @{ Shutdown = $true }; ExpectedMethod = 'Post'; ExpectedPath = '/nodes/pve01/qemu/101/status/shutdown' }
        @{ Command = 'Restart-ProxmoxVM'; Extra = @{}; ExpectedMethod = 'Post'; ExpectedPath = '/nodes/pve01/qemu/101/status/reboot' }
        @{ Command = 'Remove-ProxmoxVM'; Extra = @{ Confirm = $false }; ExpectedMethod = 'Delete'; ExpectedPath = '/nodes/pve01/qemu/101' }
    ) {
        $result = & $Command -VMId 101 -Connection $connection @Extra

        $result | Should -Be 'UPID:pve01:task'
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq $ExpectedMethod -and $Path -eq $ExpectedPath
        }
    }

    It 'waits for the task and returns its status with -Wait' {
        $result = Start-ProxmoxVM -VMId 101 -Connection $connection -Wait -TimeoutSeconds 30

        $result.exitstatus | Should -Be 'OK'
        Should -Invoke Wait-ProxmoxTaskInternal -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $UPID -eq 'UPID:pve01:task' -and $Node -eq 'pve01' -and $TimeoutSeconds -eq 30
        }
    }

    It 'does not call the API with -WhatIf' {
        Stop-ProxmoxVM -VMId 101 -Connection $connection -WhatIf
        Remove-ProxmoxVM -VMId 101 -Connection $connection -WhatIf

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 0 -Exactly
    }

    It 'accepts VMs from the pipeline by VMId and honours an explicit node' {
        @([pscustomobject]@{ VMId = 101 }, [pscustomobject]@{ VMId = 102 }) |
            Start-ProxmoxVM -Connection $connection -Node pve02 | Out-Null

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Path -eq '/nodes/pve02/qemu/101/status/start' }
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Path -eq '/nodes/pve02/qemu/102/status/start' }
    }

    It 'saves VM state to disk with Save-ProxmoxVM' {
        Save-ProxmoxVM -VMId 101 -Connection $connection | Out-Null

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Path -eq '/nodes/pve01/qemu/101/status/suspend' -and $Body.todisk -eq $true
        }
    }

    It 'uses each piped VM''s own node' {
        @([pscustomobject]@{ VMId = 101; Node = 'pve01' }, [pscustomobject]@{ VMId = 201; Node = 'pve02' }) |
            Stop-ProxmoxVM -Connection $connection | Out-Null

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Path -eq '/nodes/pve01/qemu/101/status/stop' }
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Path -eq '/nodes/pve02/qemu/201/status/stop' }
    }
}

Describe 'Get-ProxmoxVM' {
    BeforeEach {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @(
                [pscustomobject]@{ type = 'qemu'; vmid = 101; name = 'web01'; node = 'pve01'; status = 'running' }
                [pscustomobject]@{ type = 'qemu'; vmid = 102; name = 'web02'; node = 'pve02'; status = 'stopped'; cpu = 0; maxcpu = 2; mem = 0; maxmem = 2GB; uptime = 0 }
                [pscustomobject]@{ type = 'qemu'; vmid = 9000; name = 'ubuntu-template'; node = 'pve01'; status = 'stopped'; maxcpu = 1; maxmem = 1GB; template = 1 }
                [pscustomobject]@{ type = 'lxc'; vmid = 300; name = 'ct01'; node = 'pve01'; status = 'running' }
            )
        } -ParameterFilter { $Path -eq '/cluster/resources' }

        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            [pscustomobject]@{
                cores = 2; sockets = 2; memory = '4096'; balloon = 1024; onboot = 1; bios = 'ovmf'; ostype = 'l26'; agent = 'enabled=1,fstrim_cloned_disks=1'
                description = 'Web server'; tags = 'prod;web'; net1 = 'e1000,bridge=vmbr1'; net0 = 'virtio=BC:24:11:00:00:01,bridge=vmbr0,tag=20'
                template = if ($Path -like '*/9000/*') { 1 } else { $null }
            }
        } -ParameterFilter { $Path -like '/nodes/*/qemu/*/config' }

        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            $id = [int] ($Path -split '/')[4]
            switch ($id) {
                101 { [pscustomobject]@{ status = 'running'; qmpstatus = 'running'; cpu = 0.256; cpus = 4; mem = 2GB; maxmem = 4GB; uptime = 3725 } }
                default { [pscustomobject]@{ status = 'stopped'; qmpstatus = 'stopped'; cpu = 0; cpus = 2; mem = 0; maxmem = 2GB; uptime = 0 } }
            }
        } -ParameterFilter { $Path -like '/nodes/*/qemu/*/status/current' }

        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            [pscustomobject]@{
                result = @(
                    [pscustomobject]@{ name = 'lo'; 'hardware-address' = '00:00:00:00:00:00'; 'ip-addresses' = @(
                        [pscustomobject]@{ 'ip-address' = '127.0.0.1'; 'ip-address-type' = 'ipv4' }
                        [pscustomobject]@{ 'ip-address' = '::1'; 'ip-address-type' = 'ipv6' }
                    ) }
                    [pscustomobject]@{ name = 'eth0'; 'hardware-address' = 'bc:24:11:00:00:01'; 'ip-addresses' = @(
                        [pscustomobject]@{ 'ip-address' = 'fe80::be24:11ff:fe00:1'; 'ip-address-type' = 'ipv6' }
                        [pscustomobject]@{ 'ip-address' = '2001:db8::10'; 'ip-address-type' = 'ipv6' }
                        [pscustomobject]@{ 'ip-address' = '10.0.20.15'; 'ip-address-type' = 'ipv4' }
                    ) }
                    [pscustomobject]@{ name = 'docker0'; 'hardware-address' = '02:42:ac:11:00:01'; 'ip-addresses' = @(
                        [pscustomobject]@{ 'ip-address' = '172.17.0.1'; 'ip-address-type' = 'ipv4' }
                    ) }
                )
            }
        } -ParameterFilter { $Path -like '/nodes/*/qemu/*/agent/network-get-interfaces' }
    }

    It 'reports guest IP addresses for the VM''s own NICs, IPv4 first' {
        $vm = Get-ProxmoxVM -VMId 101 -Connection $connection

        $vm.IPAddresses | Should -Be @('10.0.20.15', '2001:db8::10')
        $vm.NetworkAdapters[0].IPAddresses | Should -Be @('10.0.20.15', '2001:db8::10')
        $vm.NetworkAdapters[1].IPAddresses.Count | Should -Be 0
    }

    It 'does not query the guest agent for stopped VMs or VMs without the agent' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { [pscustomobject]@{ memory = 1024; net0 = 'virtio=BC:24:11:00:00:01,bridge=vmbr0' } } -ParameterFilter { $Path -like '/nodes/*/qemu/101/config' }

        (Get-ProxmoxVM -VMId 101, 102 -Connection $connection).IPAddresses | Should -BeNullOrEmpty
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 0 -Exactly -ParameterFilter { $Path -like '*/agent/*' }
    }

    It 'returns the VM without IP addresses when the guest agent is not running' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { throw 'QEMU guest agent is not running' } -ParameterFilter { $Path -like '*/agent/*' }

        $vm = Get-ProxmoxVM -VMId 101 -Connection $connection -ErrorAction Stop

        $vm.Name | Should -Be 'web01'
        $vm.IPAddresses.Count | Should -Be 0
    }

    It 'returns Hyper-V style VM objects built from resources and configuration' {
        $vm = Get-ProxmoxVM -VMId 101 -Connection $connection

        $vm.PSObject.TypeNames | Should -Contain 'PSProxmox.VM'
        $vm.Name | Should -Be 'web01'
        $vm.State | Should -Be 'Running'
        $vm.CPUUsage | Should -Be 26
        $vm.ProcessorCount | Should -Be 4
        $vm.MemoryAssigned | Should -Be 2GB
        $vm.MemoryStartup | Should -Be 4GB
        $vm.MemoryMinimum | Should -Be 1GB
        $vm.MemoryMaximum | Should -Be 4GB
        $vm.DynamicMemoryEnabled | Should -BeTrue
        $vm.Uptime | Should -Be ([timespan]::FromSeconds(3725))
        $vm.AutomaticStartAction | Should -Be 'Start'
        $vm.Notes | Should -Be 'Web server'
        $vm.Tags | Should -Be @('prod', 'web')
        $vm.Firmware | Should -Be 'OVMF'
        $vm.OperatingSystem | Should -Be 'l26'
        $vm.QemuGuestAgent | Should -BeTrue
        $vm.IsTemplate | Should -BeFalse
        $vm.NetworkAdapters.Name | Should -Be @('net0', 'net1')
        $vm.NetworkAdapters[0].VlanId | Should -Be 20
        $vm.Configuration.cores | Should -Be 2
        $vm.Connection | Should -Be 'test'
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Path -eq '/nodes/pve01/qemu/101/config' }
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Path -eq '/nodes/pve01/qemu/101/status/current' }
    }

    It 'ignores stale cluster resource data for a newly created or renamed VM' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @([pscustomobject]@{ type = 'qemu'; vmid = 101; name = 'deleted-vm'; node = 'pve01'; status = 'running'; maxcpu = 8; mem = 6GB; maxmem = 8GB; tags = 'old' })
        } -ParameterFilter { $Path -eq '/cluster/resources' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { [pscustomobject]@{ name = 'new-vm'; cores = 1; memory = 512 } } -ParameterFilter { $Path -like '*/config' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { [pscustomobject]@{ status = 'stopped'; mem = 0; uptime = 0 } } -ParameterFilter { $Path -like '*/status/current' }

        $vm = Get-ProxmoxVM -Name new-vm -Connection $connection

        $vm.Name | Should -Be 'new-vm'
        $vm.State | Should -Be 'Stopped'
        $vm.ProcessorCount | Should -Be 1
        $vm.MemoryStartup | Should -Be 512MB
        $vm.MemoryAssigned | Should -Be 0
        $vm.Tags.Count | Should -Be 0
        Get-ProxmoxVM -Name deleted-vm -Connection $connection -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
    }

    It 'reports a paused VM as Paused' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { [pscustomobject]@{ status = 'running'; qmpstatus = 'paused' } } -ParameterFilter { $Path -like '*/status/current' }

        (Get-ProxmoxVM -VMId 101 -Connection $connection).State | Should -Be 'Paused'
    }

    It 'treats a balloon equal to memory as static memory' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { [pscustomobject]@{ memory = 2048; balloon = 2048 } } -ParameterFilter { $Path -like '/nodes/*/config' }

        $vm = Get-ProxmoxVM -VMId 102 -Connection $connection

        $vm.DynamicMemoryEnabled | Should -BeFalse
        $vm.MemoryMinimum | Should -Be 2GB
        $vm.ProcessorCount | Should -Be 2
        $vm.Firmware | Should -Be 'SeaBIOS'
        $vm.AutomaticStartAction | Should -Be 'Nothing'
        $vm.Tags.Count | Should -Be 0
    }

    It 'lists QEMU VMs only, including templates' {
        $vms = @(Get-ProxmoxVM -Connection $connection)

        $vms.VMId | Should -Be @(101, 102, 9000)
        ($vms | Where-Object VMId -EQ 9000).IsTemplate | Should -BeTrue
    }

    It 'filters by node, reading each VM config from its own node' {
        $vms = @(Get-ProxmoxVM -Connection $connection -Node pve02)

        $vms.VMId | Should -Be @(102)
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Path -eq '/nodes/pve02/qemu/102/config' }
    }

    It 'matches names with wildcards and returns each VM once' {
        $vms = @(Get-ProxmoxVM 'web*', 'web01' -Connection $connection)

        $vms.VMId | Should -Be @(101, 102)
    }

    It 'writes a non-terminating error for an exact name or VMId that is not found' {
        $vms = @(Get-ProxmoxVM -Name 'missing', 'web01' -Connection $connection -ErrorVariable nameErrors -ErrorAction SilentlyContinue)
        Get-ProxmoxVM -VMId 999 -Connection $connection -ErrorVariable idErrors -ErrorAction SilentlyContinue

        $vms.Name | Should -Be @('web01')
        $nameErrors[0].FullyQualifiedErrorId | Should -BeLike 'VMNotFound*'
        $idErrors[0].Exception.Message | Should -Be 'No virtual machine with VMId 999 was found.'
    }

    It 'returns nothing without an error when a wildcard matches no VMs' {
        Get-ProxmoxVM -Name 'db*' -Connection $connection -ErrorVariable wildcardErrors | Should -BeNullOrEmpty
        $wildcardErrors.Count | Should -Be 0
    }

    It 'accepts VMs from the pipeline' {
        $vms = @([pscustomobject]@{ VMId = 101 }, [pscustomobject]@{ VMId = 102 }) | Get-ProxmoxVM -Connection $connection

        @($vms).VMId | Should -Be @(101, 102)
    }

    It 'shows State, VMId, and Name first, then Hyper-V style columns' {
        $table = Get-ProxmoxVM -VMId 101 -Connection $connection | Format-Table | Out-String

        $table | Should -Match 'State\s+VMId\s+Name\s+CPUUsage\(%\)\s+MemoryAssigned\(M\)\s+Uptime\s+IPAddress\s+Node'
        $table | Should -Match 'Running\s+101\s+web01\s+26\s+2048\s+01:02:05\s+10\.0\.20\.15\s+pve01'
    }
}

Describe 'Set-ProxmoxVM' {
    BeforeEach {
        $script:requests = [System.Collections.Generic.List[object]]::new()
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            $script:requests.Add([pscustomobject]@{ Method = $Method; Path = $Path; Body = $Body })
        }
    }

    It 'maps Hyper-V style settings to Proxmox config keys' {
        Set-ProxmoxVM -VMId 101 -Connection $connection -ProcessorCount 4 -MemoryStartupBytes 8GB -DynamicMemory -MemoryMinimumBytes 2GB `
            -NewVMName web01-new -Notes 'Updated' -AutomaticStartAction Start -Tag prod, web -QemuGuestAgent $true

        $requests.Count | Should -Be 1
        $requests[0].Method | Should -Be 'Put'
        $requests[0].Path | Should -Be '/nodes/pve01/qemu/101/config'
        $body = $requests[0].Body
        $body.cores | Should -Be 4
        $body.sockets | Should -Be 1
        $body.memory | Should -Be 8192
        $body.balloon | Should -Be 2048
        $body.name | Should -Be 'web01-new'
        $body.description | Should -Be 'Updated'
        $body.onboot | Should -BeTrue
        $body.tags | Should -Be 'prod;web'
        $body.agent | Should -BeTrue
        $body.ContainsKey('delete') | Should -BeFalse
    }

    It 'sends only the settings that were specified' {
        Set-ProxmoxVM -VMId 101 -Connection $connection -MemoryStartupBytes 2GB

        @($requests[0].Body.Keys) | Should -Be @('memory')
    }

    It 'clears memory floor, notes, and tags by deleting their keys' {
        Set-ProxmoxVM -VMId 101 -Connection $connection -StaticMemory -Notes '' -Tag @()

        $requests[0].Body.delete -split ',' | Sort-Object | Should -Be @('balloon', 'description', 'tags')
    }

    It 'rejects <Case>' -ForEach @(
        @{ Case = 'memory that is not a whole number of MB'; Parameters = @{ MemoryStartupBytes = 1.5MB }; Message = '*whole number of megabytes*' }
        @{ Case = '-DynamicMemory without a minimum'; Parameters = @{ DynamicMemory = $true }; Message = '*requires -MemoryMinimumBytes*' }
        @{ Case = '-StaticMemory with a minimum'; Parameters = @{ StaticMemory = $true; MemoryMinimumBytes = 1GB }; Message = '*cannot be used with -StaticMemory*' }
        @{ Case = 'a minimum above startup memory'; Parameters = @{ MemoryStartupBytes = 1GB; MemoryMinimumBytes = 2GB }; Message = '*cannot be greater than*' }
    ) {
        { Set-ProxmoxVM -VMId 101 -Connection $connection @Parameters } | Should -Throw $Message
        $requests.Count | Should -Be 0
    }

    It 'makes no request when nothing is specified' {
        Set-ProxmoxVM -VMId 101 -Connection $connection

        $requests.Count | Should -Be 0
    }

    It 'does not change the VM with -WhatIf' {
        Set-ProxmoxVM -VMId 101 -Connection $connection -ProcessorCount 2 -WhatIf

        $requests.Count | Should -Be 0
    }

    It 'updates each piped VM on its own node and returns it with -PassThru' {
        Mock Get-ProxmoxVM -ModuleName PSProxmox { [pscustomobject]@{ VMId = $VMId[0]; Node = $Node } }

        $result = @(
            [pscustomobject]@{ VMId = 101; Node = 'pve01' }
            [pscustomobject]@{ VMId = 201; Node = 'pve02' }
        ) | Set-ProxmoxVM -Connection $connection -ProcessorCount 2 -PassThru

        $requests.Path | Should -Be @('/nodes/pve01/qemu/101/config', '/nodes/pve02/qemu/201/config')
        $result.VMId | Should -Be @(101, 201)
        $result.Node | Should -Be @('pve01', 'pve02')
    }
}

Describe 'New-ProxmoxVM' {
    BeforeEach {
        $script:requests = [System.Collections.Generic.List[object]]::new()
        Mock Test-ProxmoxVMIdAvailable -ModuleName PSProxmox { $true }
        Mock Get-ProxmoxNextVMId -ModuleName PSProxmox { 150 }
        Mock Wait-ProxmoxTaskInternal -ModuleName PSProxmox { [pscustomobject]@{ status = 'stopped'; exitstatus = 'OK' } }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            $script:requests.Add([pscustomobject]@{ Method = $Method; Path = $Path; Body = $Body })
            'UPID:pve01:task'
        }
    }

    It 'allocates a VMID and applies sensible defaults' {
        $result = New-ProxmoxVM -Name vm01 -Connection $connection

        $result.VMId | Should -Be 150
        $result.Node | Should -Be 'pve01'
        $body = $requests[0].Body
        $requests[0].Path | Should -Be '/nodes/pve01/qemu'
        $body.vmid | Should -Be 150
        $body.cores | Should -Be 1
        $body.memory | Should -Be 1024
        $body.scsihw | Should -Be 'virtio-scsi-single'
        $body.bios | Should -Be 'seabios'
        $body.net0 | Should -Be 'virtio,bridge=vmbr0'
    }

    It 'throws when an explicit VMID is already in use' {
        Mock Test-ProxmoxVMIdAvailable -ModuleName PSProxmox { $false }

        { New-ProxmoxVM -Name vm01 -VMId 101 -Connection $connection } | Should -Throw '*VMId 101 is already in use*'
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 0 -Exactly
    }

    It 'requires -Storage when -DiskGB is supplied' {
        { New-ProxmoxVM -Name vm01 -DiskGB 32 -Connection $connection } | Should -Throw '*-Storage is required*'
    }

    It 'maps hardware options to Proxmox config keys' {
        New-ProxmoxVM -Name vm01 -Connection $connection `
            -ProcessorCount 4 -MemoryGB 8 -Storage local-lvm -DiskGB 64 -DiskInterface VirtIOBlock -SSD -Discard `
            -Firmware OVMF -ScsiController PVScsi -Machine q35 -OperatingSystem l26 | Out-Null

        $body = $requests[0].Body
        $body.cores | Should -Be 4
        $body.memory | Should -Be 8192
        $body.virtio0 | Should -Be 'local-lvm:64,ssd=1,discard=on'
        $body.ContainsKey('scsi0') | Should -BeFalse
        $body.bios | Should -Be 'ovmf'
        $body.scsihw | Should -Be 'pvscsi'
        $body.machine | Should -Be 'q35'
        $body.ostype | Should -Be 'l26'
    }

    It 'keeps an explicit boot order when an ISO is attached' {
        New-ProxmoxVM -Name vm01 -Connection $connection -Iso 'local:iso/a.iso' -BootOrder 'order=scsi0;ide2' | Out-Null

        $requests[0].Body.boot | Should -Be 'order=scsi0;ide2'
    }

    It 'builds cloud-init networking, DNS, SSH keys, and password' {
        $password = ConvertTo-SecureString 'P@ss' -AsPlainText -Force
        New-ProxmoxVM -Name vm01 -Connection $connection -CloudInit -CloudInitStorage ceph `
            -CloudInitPassword $password -IPAddress '10.0.0.5/24' -Gateway '10.0.0.1' `
            -NameServer 1.1.1.1, 8.8.8.8 -SearchDomain lab.test -SshPublicKey 'ssh-ed25519 AAA a', 'ssh-ed25519 BBB b' | Out-Null

        $body = $requests[0].Body
        $body.ide3 | Should -Be 'ceph:cloudinit'
        $body.cipassword | Should -Be 'P@ss'
        $body.ipconfig0 | Should -Be 'ip=10.0.0.5/24,gw=10.0.0.1'
        $body.nameserver | Should -Be '1.1.1.1 8.8.8.8'
        $body.searchdomain | Should -Be 'lab.test'
        $body.sshkeys | Should -Be 'ssh-ed25519%20AAA%20a%0Assh-ed25519%20BBB%20b'
    }

    It 'creates one NIC per -NetworkAdapter hashtable' {
        New-ProxmoxVM -Name fw01 -Connection $connection -NetworkAdapter @(
            @{ Bridge = 'vmbr0' }
            @{ Model = 'E1000'; Bridge = 'vmbr1'; VlanId = 20 }
        ) | Out-Null

        $body = $requests[0].Body
        $body.net0 | Should -Be 'virtio,bridge=vmbr0'
        $body.net1 | Should -Be 'e1000,bridge=vmbr1,tag=20'
    }

    It 'clones a template, applies config without identity keys, then starts it' {
        $result = New-ProxmoxVM -TemplateVMId 9000 -Name app01 -Storage local-lvm -FullClone -ProcessorCount 2 -Start -Wait -Connection $connection

        $requests.Count | Should -Be 3
        $requests[0].Method | Should -Be 'Post'
        $requests[0].Path | Should -Be '/nodes/pve01/qemu/9000/clone'
        $requests[0].Body.newid | Should -Be 150
        $requests[0].Body.full | Should -BeTrue

        $requests[1].Method | Should -Be 'Put'
        $requests[1].Path | Should -Be '/nodes/pve01/qemu/150/config'
        $requests[1].Body.cores | Should -Be 2
        $requests[1].Body.Keys | Should -Not -Contain 'vmid'
        $requests[1].Body.Keys | Should -Not -Contain 'name'
        $requests[1].Body.Keys | Should -Not -Contain 'start'

        $requests[2].Path | Should -Be '/nodes/pve01/qemu/150/status/start'
        $result.TemplateVMId | Should -Be 9000
        $result.Task.exitstatus | Should -Be 'OK'
        Should -Invoke Wait-ProxmoxTaskInternal -ModuleName PSProxmox -Times 3 -Exactly
    }

    It 'does not call the API with -WhatIf' {
        New-ProxmoxVM -Name vm01 -Connection $connection -WhatIf

        $requests.Count | Should -Be 0
    }

    It 'accepts Hyper-V style byte sizes and switch name' {
        New-ProxmoxVM -Name vm01 -Connection $connection -MemoryStartupBytes 4GB -Storage local-lvm -NewVHDSizeBytes 64GB -SwitchName vmbr2 -Notes 'Built by script' -Tag lab, web | Out-Null

        $body = $requests[0].Body
        $body.memory | Should -Be 4096
        $body.scsi0 | Should -Be 'local-lvm:64'
        $body.net0 | Should -Be 'virtio,bridge=vmbr2'
        $body.description | Should -Be 'Built by script'
        $body.tags | Should -Be 'lab;web'
    }

    It 'rejects <Case>' -ForEach @(
        @{ Case = 'more than one memory parameter'; Parameters = @{ MemoryGB = 4; MemoryStartupBytes = 4GB }; Message = '*only one of -MemoryStartupBytes*' }
        @{ Case = 'more than one disk size parameter'; Parameters = @{ Storage = 'local-lvm'; DiskGB = 32; DiskSizeBytes = 32GB }; Message = '*only one of -DiskSizeBytes*' }
        @{ Case = 'a disk size that is not whole gigabytes'; Parameters = @{ Storage = 'local-lvm'; DiskSizeBytes = 1.5GB }; Message = '*whole number of gigabytes*' }
    ) {
        { New-ProxmoxVM -Name vm01 -Connection $connection @Parameters } | Should -Throw $Message
        $requests.Count | Should -Be 0
    }

    It 'adds an EFI disk for OVMF firmware' {
        New-ProxmoxVM -Name vm01 -Connection $connection -Firmware OVMF -Storage local-lvm | Out-Null

        $requests[0].Body.efidisk0 | Should -Be 'local-lvm:1,efitype=4m'
    }

    It 'adds Secure Boot keys and a TPM when requested' {
        New-ProxmoxVM -Name vm01 -Connection $connection -Firmware OVMF -SecureBoot -TpmVersion v2.0 -Storage local-lvm | Out-Null

        $requests[0].Body.efidisk0 | Should -Be 'local-lvm:1,efitype=4m,pre-enrolled-keys=1'
        $requests[0].Body.tpmstate0 | Should -Be 'local-lvm:1,version=v2.0'
    }

    It 'defaults Windows 11 VMs to UEFI, q35, Secure Boot, and TPM 2.0' {
        New-ProxmoxVM -Name win01 -Connection $connection -OperatingSystem win11 -Storage local-lvm | Out-Null

        $body = $requests[0].Body
        $body.bios | Should -Be 'ovmf'
        $body.machine | Should -Be 'q35'
        $body.efidisk0 | Should -Be 'local-lvm:1,efitype=4m,pre-enrolled-keys=1'
        $body.tpmstate0 | Should -Be 'local-lvm:1,version=v2.0'
    }

    It 'lets Windows 11 defaults be overridden' {
        New-ProxmoxVM -Name win01 -Connection $connection -OperatingSystem win11 -Storage local-lvm -SecureBoot:$false -Machine pc | Out-Null

        $requests[0].Body.efidisk0 | Should -Be 'local-lvm:1,efitype=4m'
        $requests[0].Body.machine | Should -Be 'pc'
    }

    It 'warns instead of failing when a Windows 11 VM has no storage for TPM and EFI disks' {
        New-ProxmoxVM -Name win01 -Connection $connection -OperatingSystem win11 -WarningVariable warnings -WarningAction SilentlyContinue | Out-Null

        $warnings[0] | Should -BeLike '*Pass -Storage*'
        $requests[0].Body.bios | Should -Be 'ovmf'
        $requests[0].Body.ContainsKey('tpmstate0') | Should -BeFalse
    }

    It 'rejects <Case>' -ForEach @(
        @{ Case = 'Secure Boot with SeaBIOS'; Parameters = @{ SecureBoot = $true; Storage = 'local-lvm' }; Message = '*requires -Firmware OVMF*' }
        @{ Case = 'a TPM without storage'; Parameters = @{ TpmVersion = 'v2.0' }; Message = '*-Storage is required for -SecureBoot and -TpmVersion*' }
    ) {
        { New-ProxmoxVM -Name vm01 -Connection $connection @Parameters } | Should -Throw $Message
    }

    It 'attaches several ISOs and boots from the first, then the disk' {
        New-ProxmoxVM -Name win01 -Connection $connection -Storage local-lvm -DiskGB 80 -Iso 'local:iso/win11.iso', 'local:iso/virtio-win.iso' | Out-Null

        $body = $requests[0].Body
        $body.ide2 | Should -Be 'local:iso/win11.iso,media=cdrom'
        $body.ide0 | Should -Be 'local:iso/virtio-win.iso,media=cdrom'
        $body.boot | Should -Be 'order=ide2;scsi0'
    }

    It 'skips slots already used by an IDE disk' {
        New-ProxmoxVM -Name vm01 -Connection $connection -Storage local-lvm -DiskGB 10 -DiskInterface IDE -Iso 'local:iso/a.iso', 'local:iso/b.iso' | Out-Null

        $body = $requests[0].Body
        $body.ide0 | Should -Be 'local-lvm:10'
        $body.ide2 | Should -Be 'local:iso/a.iso,media=cdrom'
        $body.ide1 | Should -Be 'local:iso/b.iso,media=cdrom'
        $body.boot | Should -Be 'order=ide2;ide0'
    }

    It 'keeps all template settings when cloning without hardware parameters' {
        New-ProxmoxVM -TemplateVMId 9000 -Name app01 -Storage local-lvm -Connection $connection | Out-Null

        $requests.Count | Should -Be 1
        $requests[0].Path | Should -Be '/nodes/pve01/qemu/9000/clone'
        Should -Invoke Wait-ProxmoxTaskInternal -ModuleName PSProxmox -Times 0 -Exactly
    }

    It 'waits for the clone before configuring it, even without -Wait' {
        New-ProxmoxVM -TemplateVMId 9000 -Name app01 -MemoryStartupBytes 2GB -Connection $connection | Out-Null

        @($requests[1].Body.Keys) | Should -Be @('memory')
        Should -Invoke Wait-ProxmoxTaskInternal -ModuleName PSProxmox -Times 1 -Exactly
    }

    It 'does not accept disk parameters when cloning' {
        { New-ProxmoxVM -TemplateVMId 9000 -Name app01 -Storage local-lvm -DiskGB 10 -Connection $connection } | Should -Throw
    }
}

Describe 'Move-ProxmoxVM' {
    BeforeEach {
        $script:requests = [System.Collections.Generic.List[object]]::new()
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            $script:requests.Add([pscustomobject]@{ Method = $Method; Path = $Path; Body = $Body })
            'UPID:pve01:migrate'
        } -ParameterFilter { $Method -eq 'Post' }
    }

    It 'live-migrates a running VM' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { [pscustomobject]@{ status = 'running' } } -ParameterFilter { $Path -like '*/status/current' }

        Move-ProxmoxVM -VMId 101 -Connection $connection -DestinationNode pve02 | Should -Be 'UPID:pve01:migrate'

        $requests[0].Path | Should -Be '/nodes/pve01/qemu/101/migrate'
        $requests[0].Body.target | Should -Be 'pve02'
        $requests[0].Body.online | Should -BeTrue
        $requests[0].Body.ContainsKey('with-local-disks') | Should -BeFalse
    }

    It 'moves a stopped VM offline, with local disks and a target storage' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { [pscustomobject]@{ status = 'stopped' } } -ParameterFilter { $Path -like '*/status/current' }

        Move-ProxmoxVM -VMId 101 -Connection $connection -DestinationHost pve02 -IncludeStorage -DestinationStorage local-zfs | Out-Null

        $requests[0].Body.online | Should -BeFalse
        $requests[0].Body['with-local-disks'] | Should -BeTrue
        $requests[0].Body.targetstorage | Should -Be 'local-zfs'
    }

    It 'refuses to move a VM to the node it is already on' {
        { Move-ProxmoxVM -VMId 101 -Connection $connection -DestinationNode pve01 } | Should -Throw '*already on node*'
        $requests.Count | Should -Be 0
    }
}

Describe 'Set-ProxmoxVM hardware settings' {
    BeforeEach {
        $script:requests = [System.Collections.Generic.List[object]]::new()
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { [pscustomobject]@{ bios = 'seabios' } } -ParameterFilter { $Method -eq 'Get' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { $script:requests.Add([pscustomobject]@{ Body = $Body }) } -ParameterFilter { $Method -eq 'Put' }
    }

    It 'sets CPU type, boot order, machine, and OS type' {
        Set-ProxmoxVM -VMId 101 -Connection $connection -CpuType host -BootOrder scsi0, ide2, net0 -Machine q35 -OperatingSystem win11

        $body = $requests[0].Body
        $body.cpu | Should -Be 'host'
        $body.boot | Should -Be 'order=scsi0;ide2;net0'
        $body.machine | Should -Be 'q35'
        $body.ostype | Should -Be 'win11'
    }

    It 'switches to UEFI and adds an EFI disk when the VM has none' {
        Set-ProxmoxVM -VMId 101 -Connection $connection -Firmware OVMF -Storage local-lvm

        $requests[0].Body.bios | Should -Be 'ovmf'
        $requests[0].Body.efidisk0 | Should -Be 'local-lvm:1,efitype=4m'
    }

    It 'warns when switching to UEFI without storage for an EFI disk' {
        Set-ProxmoxVM -VMId 101 -Connection $connection -Firmware OVMF -WarningVariable warnings -WarningAction SilentlyContinue

        $warnings[0] | Should -BeLike '*Pass -Storage*'
        $requests[0].Body.ContainsKey('efidisk0') | Should -BeFalse
    }

    It 'clears the boot order and machine type with empty values' {
        Set-ProxmoxVM -VMId 101 -Connection $connection -BootOrder @() -Machine ''

        $requests[0].Body.delete -split ',' | Sort-Object | Should -Be @('boot', 'machine')
    }
}