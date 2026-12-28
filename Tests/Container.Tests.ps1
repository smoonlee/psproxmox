BeforeAll {
    Import-Module "$PSScriptRoot/../PSProxmox.psd1" -Force

    $script:connection = [pscustomobject]@{
        PSTypeName = 'PSProxmox.Connection'
        Id = 'test'
        DefaultNode = 'pve01'
    }
}

Describe 'Get-ProxmoxContainer' {
    BeforeEach {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @(
                [pscustomobject]@{ type = 'lxc'; vmid = 200; name = 'stale-name'; node = 'pve01'; status = 'running' }
                [pscustomobject]@{ type = 'lxc'; vmid = 201; name = 'db01'; node = 'pve02'; status = 'stopped' }
                [pscustomobject]@{ type = 'qemu'; vmid = 101; name = 'web01'; node = 'pve01' }
            )
        } -ParameterFilter { $Path -eq '/cluster/resources' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            if ($Path -like '*/200/*') {
                [pscustomobject]@{
                    hostname = 'ct01'; cores = 2; memory = 1024; swap = 512; onboot = 1; ostype = 'debian'; unprivileged = 1; tags = 'lab'
                    description = 'Test container'; rootfs = 'local-lvm:vm-200-disk-0,size=8G'
                    net0 = 'name=eth0,bridge=vmbr0,hwaddr=BC:24:11:00:00:20,ip=dhcp,type=veth'
                }
            }
            else {
                [pscustomobject]@{ hostname = 'db01'; memory = 2048; swap = 0 }
            }
        } -ParameterFilter { $Path -like '*/config' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            if ($Path -like '*/200/*') { [pscustomobject]@{ status = 'running'; cpu = 0.05; cpus = 2; mem = 256MB; uptime = 60 } }
            else { [pscustomobject]@{ status = 'stopped'; cpus = 4 } }
        } -ParameterFilter { $Path -like '*/status/current' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @(
                [pscustomobject]@{ name = 'lo'; hwaddr = '00:00:00:00:00:00'; inet = '127.0.0.1/8' }
                [pscustomobject]@{ name = 'eth0'; hwaddr = 'bc:24:11:00:00:20'; inet = '10.0.0.20/24'; inet6 = 'fe80::1/64 2001:db8::20/64' }
            )
        } -ParameterFilter { $Path -like '*/interfaces' }
    }

    It 'returns containers only, with details from config, status, and interfaces' {
        $containers = @(Get-ProxmoxContainer -Connection $connection)

        $containers.VMId | Should -Be @(200, 201)
        $ct = $containers[0]
        $ct.PSObject.TypeNames | Should -Contain 'PSProxmox.Container'
        $ct.Name | Should -Be 'ct01'
        $ct.State | Should -Be 'Running'
        $ct.CPUUsage | Should -Be 5
        $ct.ProcessorCount | Should -Be 2
        $ct.MemoryStartup | Should -Be 1GB
        $ct.SwapBytes | Should -Be 512MB
        $ct.MemoryAssigned | Should -Be 256MB
        $ct.AutomaticStartAction | Should -Be 'Start'
        $ct.Unprivileged | Should -BeTrue
        $ct.RootDiskStorage | Should -Be 'local-lvm'
        $ct.RootDiskSizeBytes | Should -Be 8GB
        $ct.IPAddresses | Should -Be @('10.0.0.20', '2001:db8::20')
        $ct.NetworkAdapters[0].InterfaceName | Should -Be 'eth0'
        $ct.NetworkAdapters[0].IPAddress | Should -Be 'dhcp'
        $containers[1].ProcessorCount | Should -Be 4
        $containers[1].MemoryAssigned | Should -Be 0
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Path -like '*/interfaces' }
    }

    It 'matches the current host name and reports an exact name that is not found' {
        (Get-ProxmoxContainer ct* -Connection $connection).VMId | Should -Be 200
        Get-ProxmoxContainer -Name stale-name -Connection $connection -ErrorVariable ctErrors -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        $ctErrors[0].Exception.Message | Should -Be "No container named 'stale-name' was found."
    }

    It 'shows a VM-style table' {
        (Get-ProxmoxContainer -VMId 200 -Connection $connection | Format-Table | Out-String) |
            Should -Match 'Running\s+200\s+ct01\s+5\s+256\s+00:01:00\s+10\.0\.0\.20\s+pve01'
    }
}

Describe 'New-ProxmoxContainer' {
    BeforeEach {
        Mock Get-ProxmoxNextVMId -ModuleName PSProxmox { 300 }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { 'UPID:pve01:create' }
    }

    It 'creates an unprivileged container with nesting and DHCP by default' {
        $result = New-ProxmoxContainer -Name ct01 -Template 'local:vztmpl/debian-12-standard_12.7-1_amd64.tar.zst' -Storage local-lvm -Connection $connection

        $result.VMId | Should -Be 300
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Path -eq '/nodes/pve01/lxc' -and $Body.vmid -eq 300 -and $Body.hostname -eq 'ct01' -and
            $Body.ostemplate -eq 'local:vztmpl/debian-12-standard_12.7-1_amd64.tar.zst' -and
            $Body.rootfs -eq 'local-lvm:8' -and $Body.cores -eq 1 -and $Body.memory -eq 512 -and $Body.swap -eq 512 -and
            $Body.net0 -eq 'name=eth0,bridge=vmbr0,ip=dhcp' -and $Body.unprivileged -eq $true -and $Body.features -eq 'nesting=1'
        }
    }

    It 'maps sizes, network, keys, and a privileged container without nesting' {
        $password = ConvertTo-SecureString 'P@ss' -AsPlainText -Force
        New-ProxmoxContainer -Name ct01 -Template 'local:vztmpl/alpine.tar.xz' -Storage local-lvm -DiskSizeBytes 16GB -ProcessorCount 2 `
            -MemoryStartupBytes 2GB -SwapBytes 0 -Password $password -SshPublicKey 'ssh-ed25519 AAAA a@b' -SwitchName vmbr1 -VlanId 20 `
            -IPAddress 10.0.0.30/24 -Gateway 10.0.0.1 -NameServer 1.1.1.1 -Firewall -Privileged -Notes 'DB' -Tag db -Connection $connection | Out-Null

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Body.rootfs -eq 'local-lvm:16' -and $Body.cores -eq 2 -and $Body.memory -eq 2048 -and $Body.swap -eq 0 -and
            $Body.password -eq 'P@ss' -and $Body['ssh-public-keys'] -eq 'ssh-ed25519 AAAA a@b' -and
            $Body.net0 -eq 'name=eth0,bridge=vmbr1,ip=10.0.0.30/24,gw=10.0.0.1,tag=20,firewall=1' -and
            $Body.nameserver -eq '1.1.1.1' -and $Body.unprivileged -eq $false -and -not $Body.ContainsKey('features') -and
            $Body.description -eq 'DB' -and $Body.tags -eq 'db'
        }
    }

    It 'rejects a template that is not a container template volume' {
        { New-ProxmoxContainer -Name ct01 -Template 'local:iso/a.iso' -Storage local-lvm -Connection $connection } | Should -Throw '*Get-ProxmoxContainerTemplate*'
    }
}

Describe 'Set-ProxmoxContainer and power commands' {
    BeforeEach {
        $script:requests = [System.Collections.Generic.List[object]]::new()
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            $script:requests.Add([pscustomobject]@{ Method = $Method; Path = $Path; Body = $Body })
            'UPID:pve01:task'
        }
    }

    It 'changes only the specified settings' {
        Set-ProxmoxContainer -VMId 200 -Connection $connection -ProcessorCount 4 -MemoryStartupBytes 2GB -SwapBytes 1GB -NewName ct02 -Notes '' -AutomaticStartAction Start -Tag @()

        $requests[0].Path | Should -Be '/nodes/pve01/lxc/200/config'
        $body = $requests[0].Body
        $body.cores | Should -Be 4
        $body.memory | Should -Be 2048
        $body.swap | Should -Be 1024
        $body.hostname | Should -Be 'ct02'
        $body.onboot | Should -BeTrue
        $body.delete -split ',' | Sort-Object | Should -Be @('description', 'tags')
    }

    It '<Command> sends <ExpectedMethod> to <ExpectedPath>' -ForEach @(
        @{ Command = 'Start-ProxmoxContainer'; Extra = @{}; ExpectedMethod = 'Post'; ExpectedPath = '/nodes/pve01/lxc/200/status/start' }
        @{ Command = 'Stop-ProxmoxContainer'; Extra = @{}; ExpectedMethod = 'Post'; ExpectedPath = '/nodes/pve01/lxc/200/status/stop' }
        @{ Command = 'Stop-ProxmoxContainer'; Extra = @{ Shutdown = $true }; ExpectedMethod = 'Post'; ExpectedPath = '/nodes/pve01/lxc/200/status/shutdown' }
        @{ Command = 'Restart-ProxmoxContainer'; Extra = @{}; ExpectedMethod = 'Post'; ExpectedPath = '/nodes/pve01/lxc/200/status/reboot' }
        @{ Command = 'Remove-ProxmoxContainer'; Extra = @{ Confirm = $false }; ExpectedMethod = 'Delete'; ExpectedPath = '/nodes/pve01/lxc/200' }
    ) {
        & $Command -VMId 200 -Connection $connection @Extra | Should -Be 'UPID:pve01:task'

        $requests[0].Method | Should -Be $ExpectedMethod
        $requests[0].Path | Should -Be $ExpectedPath
    }
}

Describe 'Container templates' {
    It 'lists downloaded templates on storage that holds them' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { @([pscustomobject]@{ storage = 'local'; active = 1 }) } -ParameterFilter { $Path -eq '/nodes/pve01/storage' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @([pscustomobject]@{ volid = 'local:vztmpl/debian-12-standard_12.7-1_amd64.tar.zst'; size = 120MB })
        } -ParameterFilter { $Path -eq '/nodes/pve01/storage/local/content' }

        $template = Get-ProxmoxContainerTemplate -Connection $connection

        $template.Name | Should -Be 'debian-12-standard_12.7-1_amd64.tar.zst'
        $template.VolumeId | Should -Be 'local:vztmpl/debian-12-standard_12.7-1_amd64.tar.zst'
        $template.SizeBytes | Should -Be 120MB
    }

    It 'lists the downloadable catalog with -Available and filters by name' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @(
                [pscustomobject]@{ template = 'alpine-3.21-default_20250108_amd64.tar.xz'; os = 'alpine'; section = 'system'; headline = 'Alpine Linux' }
                [pscustomobject]@{ template = 'debian-12-standard_12.7-1_amd64.tar.zst'; os = 'debian-12'; section = 'system'; headline = 'Debian 12' }
            )
        } -ParameterFilter { $Path -eq '/nodes/pve01/aplinfo' }

        $templates = @(Get-ProxmoxContainerTemplate -Available -Name 'alpine*' -Connection $connection)

        $templates.Count | Should -Be 1
        $templates[0].OperatingSystem | Should -Be 'alpine'
    }

    It 'downloads a template from the catalog' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { 'UPID:pve01:download' }

        [pscustomobject]@{ Name = 'alpine-3.21-default_20250108_amd64.tar.xz' } | Save-ProxmoxContainerTemplate -Connection $connection | Should -Be 'UPID:pve01:download'

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Post' -and $Path -eq '/nodes/pve01/aplinfo' -and $Body.storage -eq 'local' -and $Body.template -eq 'alpine-3.21-default_20250108_amd64.tar.xz'
        }
    }
}

Describe 'Container snapshots' {
    BeforeEach {
        $script:requests = [System.Collections.Generic.List[object]]::new()
        Mock Wait-ProxmoxTaskInternal -ModuleName PSProxmox { [pscustomobject]@{ exitstatus = 'OK' } }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @(
                [pscustomobject]@{ name = 'current'; parent = 'after-update'; running = 0 }
                [pscustomobject]@{ name = 'after-update'; parent = 'clean'; snaptime = 1767000000; description = 'Patched' }
                [pscustomobject]@{ name = 'clean'; snaptime = 1766900000 }
            )
        } -ParameterFilter { $Method -eq 'Get' -and $Path -eq '/nodes/pve01/lxc/200/snapshot' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            $script:requests.Add([pscustomobject]@{ Method = $Method; Path = $Path; Body = $Body })
            'UPID:pve01:snap'
        } -ParameterFilter { $Method -ne 'Get' }
    }

    It 'lists container snapshots oldest first, without the current-state entry' {
        $snapshots = @(Get-ProxmoxContainerSnapshot -VMId 200 -Connection $connection)

        $snapshots.Name | Should -Be @('clean', 'after-update')
        $snapshots[1].PSObject.TypeNames | Should -Contain 'PSProxmox.ContainerSnapshot'
        $snapshots[1].VMId | Should -Be 200
        $snapshots[1].Node | Should -Be 'pve01'
        $snapshots[1].ParentSnapshotName | Should -Be 'clean'
        $snapshots[1].Notes | Should -Be 'Patched'
        $snapshots[1].CreationTime | Should -Be ([DateTimeOffset]::FromUnixTimeSeconds(1767000000).LocalDateTime)
        $snapshots[1].PSObject.Properties['IncludesMemory'] | Should -BeNullOrEmpty
    }

    It 'filters by name and reports an exact name that is not found' {
        (Get-ProxmoxContainerSnapshot -VMId 200 -Connection $connection -Name 'after*').Name | Should -Be 'after-update'
        Get-ProxmoxContainerSnapshot -VMId 200 -Connection $connection -Name 'missing' -ErrorVariable snapshotErrors -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        $snapshotErrors[0].Exception.Message | Should -Be "Container 200 has no snapshot named 'missing'."
    }

    It 'creates a snapshot with name and notes, without vmstate' {
        Checkpoint-ProxmoxContainer -VMId 200 -Connection $connection -SnapshotName before-upgrade -Notes 'Before upgrade' | Should -Be 'UPID:pve01:snap'

        $requests[0].Method | Should -Be 'Post'
        $requests[0].Path | Should -Be '/nodes/pve01/lxc/200/snapshot'
        $requests[0].Body.snapname | Should -Be 'before-upgrade'
        $requests[0].Body.description | Should -Be 'Before upgrade'
        $requests[0].Body.ContainsKey('vmstate') | Should -BeFalse
        (Get-Command Checkpoint-ProxmoxContainer).Parameters.ContainsKey('IncludeMemory') | Should -BeFalse
    }

    It 'generates a valid name and rejects names Proxmox does not allow' {
        Checkpoint-ProxmoxContainer -VMId 200 -Connection $connection | Out-Null
        $requests[0].Body.snapname | Should -Match '^snap-\d{8}-\d{6}$'

        { Checkpoint-ProxmoxContainer -VMId 200 -Connection $connection -SnapshotName 'before upgrade' } | Should -Throw
        { Checkpoint-ProxmoxContainer -VMId 200 -Connection $connection -SnapshotName '1st' } | Should -Throw
    }

    It 'waits and returns the snapshot with -PassThru, or the task with -Wait' {
        $snapshot = Checkpoint-ProxmoxContainer -VMId 200 -Connection $connection -SnapshotName clean -PassThru
        $snapshot.Name | Should -Be 'clean'
        $snapshot.PSObject.TypeNames | Should -Contain 'PSProxmox.ContainerSnapshot'

        (Checkpoint-ProxmoxContainer -VMId 200 -Connection $connection -SnapshotName x -Wait).exitstatus | Should -Be 'OK'
        Should -Invoke Wait-ProxmoxTaskInternal -ModuleName PSProxmox -Times 2 -Exactly -ParameterFilter { $UPID -eq 'UPID:pve01:snap' -and $Node -eq 'pve01' }
    }

    It 'rolls back, optionally starting the container' {
        Restore-ProxmoxContainerSnapshot -VMId 200 -Connection $connection -Name clean -Start -Confirm:$false | Should -Be 'UPID:pve01:snap'

        $requests[0].Method | Should -Be 'Post'
        $requests[0].Path | Should -Be '/nodes/pve01/lxc/200/snapshot/clean/rollback'
        $requests[0].Body.start | Should -BeTrue
        (Get-Command Restore-ProxmoxContainerSnapshot).ScriptBlock.Attributes.Where({ $_ -is [System.Management.Automation.CmdletBindingAttribute] }).ConfirmImpact | Should -Be 'High'
    }

    It 'removes every snapshot piped in, escaping the name' {
        Get-ProxmoxContainerSnapshot -VMId 200 -Connection $connection | Remove-ProxmoxContainerSnapshot -Connection $connection -Wait | Out-Null

        $requests.Method | Should -Be @('Delete', 'Delete')
        $requests.Path | Should -Be @('/nodes/pve01/lxc/200/snapshot/clean', '/nodes/pve01/lxc/200/snapshot/after-update')
        Should -Invoke Wait-ProxmoxTaskInternal -ModuleName PSProxmox -Times 2 -Exactly
    }
}

Describe 'Container network adapters, mount points, and disks' {
    BeforeEach {
        # A small in-memory container configuration that applies PUT /config like Proxmox does.
        $script:requests = [System.Collections.Generic.List[object]]::new()
        $script:config = [ordered]@{
            hostname = 'ct01'
            rootfs = 'local-lvm:vm-200-disk-0,size=8G'
            mp0 = 'local-lvm:vm-200-disk-1,mp=/data,backup=1,size=16G'
            mp10 = '/srv/share,mp=/share,ro=1'
            net0 = 'name=eth0,bridge=vmbr0,hwaddr=BC:24:11:00:00:20,ip=10.0.0.20/24,gw=10.0.0.1,type=veth'
        }
        $script:status = 'stopped'
        Mock Wait-ProxmoxTaskInternal -ModuleName PSProxmox { [pscustomobject]@{ exitstatus = 'OK'; upid = $UPID } }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            [pscustomobject] $script:config
        } -ParameterFilter { $Method -eq 'Get' -and $Path -eq '/nodes/pve01/lxc/200/config' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            [pscustomobject]@{ status = $script:status }
        } -ParameterFilter { $Method -eq 'Get' -and $Path -eq '/nodes/pve01/lxc/200/status/current' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            $script:requests.Add([pscustomobject]@{ Method = $Method; Path = $Path; Body = $Body })
            foreach ($key in @($Body.Keys | Where-Object { $_ -ne 'delete' })) { $script:config[$key] = $Body[$key] }
            foreach ($key in @("$($Body.delete)" -split ',' | Where-Object { $_ })) {
                $volume = ("$($script:config[$key])" -split ',')[0]
                $script:config.Remove($key)
                if ($key -match '^mp\d+$' -and $volume -match ':') { $script:config['unused0'] = $volume }
            }
            $null
        } -ParameterFilter { $Method -eq 'Put' -and $Path -eq '/nodes/pve01/lxc/200/config' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            $script:requests.Add([pscustomobject]@{ Method = $Method; Path = $Path; Body = $Body })
            'UPID:pve01:task'
        } -ParameterFilter { $Method -in 'Post', 'Delete' -or ($Method -eq 'Put' -and $Path -ne '/nodes/pve01/lxc/200/config') }
    }

    Context 'network adapters' {
        It 'gets adapters in slot order with all settings' {
            $script:config.net10 = 'name=eth10,bridge=vmbr1,hwaddr=BC:24:11:00:00:2A,ip=dhcp,ip6=2001:db8::5/64,gw6=2001:db8::1,tag=20,firewall=1,mtu=9000,rate=12.5,link_down=1'
            $script:config.net2 = 'name=eth2,bridge=vmbr0,ip=manual'

            $adapters = @(Get-ProxmoxContainerNetworkAdapter -VMId 200 -Connection $connection)

            $adapters.Name | Should -Be @('net0', 'net2', 'net10')
            $adapters[0].PSObject.TypeNames | Should -Contain 'PSProxmox.ContainerNetworkAdapter'
            $adapters[0].IPAddress | Should -Be '10.0.0.20/24'
            $adapters[0].Gateway | Should -Be '10.0.0.1'
            $adapters[0].VMId | Should -Be 200
            $adapters[0].Node | Should -Be 'pve01'
            $adapters[0].Connection | Should -Be 'test'
            $nic = $adapters[2]
            $nic.Index | Should -Be 10
            $nic.InterfaceName | Should -Be 'eth10'
            $nic.MacAddress | Should -Be 'BC:24:11:00:00:2A'
            $nic.Bridge | Should -Be 'vmbr1'
            $nic.VlanId | Should -Be 20
            $nic.IPAddress | Should -Be 'dhcp'
            $nic.IPv6Address | Should -Be '2001:db8::5/64'
            $nic.IPv6Gateway | Should -Be '2001:db8::1'
            $nic.Firewall | Should -BeTrue
            $nic.Mtu | Should -Be 9000
            $nic.RateLimitMbps | Should -Be 12.5
            $nic.LinkDown | Should -BeTrue
        }

        It 'adds an adapter in the first free slot with DHCP on vmbr0 by default' {
            Add-ProxmoxContainerNetworkAdapter -VMId 200 -Connection $connection | Should -BeNullOrEmpty

            $requests.Count | Should -Be 1
            $requests[0].Method | Should -Be 'Put'
            $requests[0].Path | Should -Be '/nodes/pve01/lxc/200/config'
            $requests[0].Body.net1 | Should -Be 'name=eth1,bridge=vmbr0,ip=dhcp'
        }

        It 'adds an adapter with every setting and returns it with -PassThru' {
            $nic = Add-ProxmoxContainerNetworkAdapter -VMId 200 -Connection $connection -Index 3 -InterfaceName lan -SwitchName vmbr1 -IPAddress 10.0.1.5/24 `
                -Gateway 10.0.1.1 -IPv6Address 2001:db8::5/64 -IPv6Gateway 2001:db8::1 -VlanId 30 -MacAddress BC:24:11:00:00:33 -Firewall -Mtu 1400 -RateLimitMbps 2.5 -PassThru

            $requests[0].Body.net3 | Should -Be 'name=lan,bridge=vmbr1,hwaddr=BC:24:11:00:00:33,ip=10.0.1.5/24,gw=10.0.1.1,ip6=2001:db8::5/64,gw6=2001:db8::1,tag=30,firewall=1,mtu=1400,rate=2.5'
            $nic.Name | Should -Be 'net3'
            $nic.InterfaceName | Should -Be 'lan'
        }

        It 'refuses a slot or interface name that is already used' {
            { Add-ProxmoxContainerNetworkAdapter -VMId 200 -Connection $connection -Index 0 } | Should -Throw '*already has a network adapter at net0*'
            { Add-ProxmoxContainerNetworkAdapter -VMId 200 -Connection $connection -InterfaceName eth0 } | Should -Throw "*interface named 'eth0'*"
            { Add-ProxmoxContainerNetworkAdapter -VMId 200 -Connection $connection -IPAddress 10.0.0.5 } | Should -Throw
            $requests.Count | Should -Be 0
        }

        It 'changes only the specified settings and keeps the MAC address and other options' {
            Set-ProxmoxContainerNetworkAdapter -VMId 200 -Connection $connection -Index 0 -Bridge vmbr1 -VlanId 40 -Firewall

            $requests[0].Body.net0 | Should -Be 'name=eth0,bridge=vmbr1,hwaddr=BC:24:11:00:00:20,ip=10.0.0.20/24,gw=10.0.0.1,type=veth,tag=40,firewall=1'
        }

        It 'switches to DHCP, dropping the gateway, and clears settings with 0 or $false' {
            $script:config.net0 = 'name=eth0,bridge=vmbr0,hwaddr=BC:24:11:00:00:20,ip=10.0.0.20/24,gw=10.0.0.1,tag=20,firewall=1,mtu=1400'

            Set-ProxmoxContainerNetworkAdapter -VMId 200 -Connection $connection -Index 0 -IPAddress dhcp -VlanId 0 -Firewall:$false -Mtu 0 -MacAddress BC:24:11:00:00:99

            $requests[0].Body.net0 | Should -Be 'name=eth0,bridge=vmbr0,hwaddr=BC:24:11:00:00:99,ip=dhcp'
        }

        It 'sends nothing when the settings already match, and refuses a missing slot' {
            Set-ProxmoxContainerNetworkAdapter -VMId 200 -Connection $connection -Index 0 -Bridge vmbr0
            $requests.Count | Should -Be 0

            { Set-ProxmoxContainerNetworkAdapter -VMId 200 -Connection $connection -Index 4 -Bridge vmbr1 } | Should -Throw '*has no network adapter at net4*'
        }

        It 'removes adapters piped in from Get-ProxmoxContainerNetworkAdapter' {
            $script:config.net1 = 'name=eth1,bridge=vmbr1,ip=dhcp'

            Get-ProxmoxContainerNetworkAdapter -VMId 200 -Connection $connection | Remove-ProxmoxContainerNetworkAdapter -Connection $connection -Confirm:$false

            $requests.Body.delete | Should -Be @('net0', 'net1')
            { Remove-ProxmoxContainerNetworkAdapter -VMId 200 -Index 5 -Connection $connection -Confirm:$false } | Should -Throw '*has no network adapter at net5*'
        }
    }

    Context 'mount points' {
        It 'lists the root disk first, then mount points in slot order' {
            $mountPoints = @(Get-ProxmoxContainerMountPoint -VMId 200 -Connection $connection)

            $mountPoints.Name | Should -Be @('rootfs', 'mp0', 'mp10')
            $mountPoints[0].PSObject.TypeNames | Should -Contain 'PSProxmox.ContainerMountPoint'
            $mountPoints[0].MountPath | Should -Be '/'
            $mountPoints[0].Storage | Should -Be 'local-lvm'
            $mountPoints[0].Volume | Should -Be 'local-lvm:vm-200-disk-0'
            $mountPoints[0].SizeBytes | Should -Be 8GB
            $mountPoints[0].Backup | Should -BeTrue
            $mountPoints[0].Index | Should -BeNullOrEmpty
            $mountPoints[1].MountPath | Should -Be '/data'
            $mountPoints[1].Index | Should -Be 0
            $mountPoints[1].SizeBytes | Should -Be 16GB
            $mountPoints[1].Backup | Should -BeTrue
            $mountPoints[1].ReadOnly | Should -BeFalse
            $mountPoints[1].VMId | Should -Be 200
            $mountPoints[1].Node | Should -Be 'pve01'
            $mountPoints[1].Connection | Should -Be 'test'
            $mountPoints[2].Storage | Should -BeNullOrEmpty
            $mountPoints[2].IsBindMount | Should -BeTrue
            $mountPoints[2].Backup | Should -BeFalse
            $mountPoints[2].ReadOnly | Should -BeTrue
        }

        It 'adds a mount point in the first free slot' {
            $mountPoint = Add-ProxmoxContainerMountPoint -VMId 200 -Connection $connection -Storage local-zfs -SizeBytes 32GB -MountPath /srv/data -PassThru

            $requests.Count | Should -Be 1
            $requests[0].Path | Should -Be '/nodes/pve01/lxc/200/config'
            $requests[0].Body.mp1 | Should -Be 'local-zfs:32,mp=/srv/data'
            $mountPoint.Name | Should -Be 'mp1'
        }

        It 'adds a backed-up, read-only mount point at a chosen slot' {
            Add-ProxmoxContainerMountPoint -VMId 200 -Connection $connection -Storage local-lvm -SizeBytes 4GB -MountPath /logs -Index 5 -Backup -ReadOnly

            $requests[0].Body.mp5 | Should -Be 'local-lvm:4,mp=/logs,backup=1,ro=1'
        }

        It 'refuses invalid sizes, paths, used slots, and used mount paths' {
            { Add-ProxmoxContainerMountPoint -VMId 200 -Connection $connection -Storage local-lvm -SizeBytes 1536MB -MountPath /x } | Should -Throw '*whole number of gigabytes*'
            { Add-ProxmoxContainerMountPoint -VMId 200 -Connection $connection -Storage local-lvm -SizeBytes 1GB -MountPath data } | Should -Throw
            { Add-ProxmoxContainerMountPoint -VMId 200 -Connection $connection -Storage local-lvm -SizeBytes 1GB -MountPath / } | Should -Throw
            { Add-ProxmoxContainerMountPoint -VMId 200 -Connection $connection -Storage local-lvm -SizeBytes 1GB -MountPath /x -Index 0 } | Should -Throw '*already has a mount point at mp0*'
            { Add-ProxmoxContainerMountPoint -VMId 200 -Connection $connection -Storage local-lvm -SizeBytes 1GB -MountPath /data } | Should -Throw "*already mounts something at '/data'*"
            $requests.Count | Should -Be 0
        }

        It 'removes a mount point and keeps the volume by default' {
            Remove-ProxmoxContainerMountPoint -VMId 200 -Connection $connection -Index 0 -Confirm:$false

            $requests.Count | Should -Be 1
            $requests[0].Body.delete | Should -Be 'mp0'
            $script:config.unused0 | Should -Be 'local-lvm:vm-200-disk-1'
        }

        It 'deletes the volume with -DeleteDisk' {
            Remove-ProxmoxContainerMountPoint -VMId 200 -Connection $connection -Index 0 -DeleteDisk -Confirm:$false

            $requests.Body.delete | Should -Be @('mp0', 'unused0')
            $script:config.Contains('unused0') | Should -BeFalse
        }

        It 'only removes a bind mount, even with -DeleteDisk' {
            Remove-ProxmoxContainerMountPoint -VMId 200 -Connection $connection -Index 10 -DeleteDisk -Confirm:$false -WarningVariable warnings -WarningAction SilentlyContinue

            $requests.Body.delete | Should -Be @('mp10')
            $warnings[0] | Should -BeLike '*bind or device mount*'
        }

        It 'refuses a missing slot and the root disk' {
            { Remove-ProxmoxContainerMountPoint -VMId 200 -Connection $connection -Index 3 -Confirm:$false } | Should -Throw '*has no mount point at mp3*'
            Get-ProxmoxContainerMountPoint -VMId 200 -Connection $connection | Where-Object Name -EQ rootfs |
                Remove-ProxmoxContainerMountPoint -Connection $connection -Confirm:$false -ErrorAction SilentlyContinue -ErrorVariable removeErrors
            $removeErrors[0].Exception.Message | Should -Be "The root disk (rootfs) of container 200 can't be removed."
            $requests.Count | Should -Be 0
        }
    }

    Context 'Resize-ProxmoxContainerDisk' {
        It 'grows the root disk by default' {
            Resize-ProxmoxContainerDisk -VMId 200 -Connection $connection -SizeBytes 20GB | Should -Be 'UPID:pve01:task'

            $requests[0].Method | Should -Be 'Put'
            $requests[0].Path | Should -Be '/nodes/pve01/lxc/200/resize'
            $requests[0].Body.disk | Should -Be 'rootfs'
            $requests[0].Body.size | Should -Be '20G'
        }

        It 'grows a mount point, in megabytes when needed, and waits with -Wait' {
            (Resize-ProxmoxContainerDisk -VMId 200 -Connection $connection -Disk mp0 -SizeBytes 16896MB -Wait).exitstatus | Should -Be 'OK'

            $requests[0].Body.disk | Should -Be 'mp0'
            $requests[0].Body.size | Should -Be '16896M'
            Should -Invoke Wait-ProxmoxTaskInternal -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $UPID -eq 'UPID:pve01:task' }
        }

        It 'uses the disk of a piped mount point, and the root disk for a piped container' {
            Get-ProxmoxContainerMountPoint -VMId 200 -Connection $connection | Where-Object Name -EQ mp0 | Resize-ProxmoxContainerDisk -Connection $connection -SizeBytes 32GB
            [pscustomobject]@{ VMId = 200; Name = 'ct01'; Node = 'pve01' } | Resize-ProxmoxContainerDisk -Connection $connection -SizeBytes 32GB

            $requests.Body.disk | Should -Be @('mp0', 'rootfs')
        }

        It 'refuses to shrink, skips the same size, and rejects bind mounts and missing disks' {
            { Resize-ProxmoxContainerDisk -VMId 200 -Connection $connection -SizeBytes 4GB } | Should -Throw "*can't be shrunk*"
            Resize-ProxmoxContainerDisk -VMId 200 -Connection $connection -SizeBytes 8GB | Should -BeNullOrEmpty
            { Resize-ProxmoxContainerDisk -VMId 200 -Connection $connection -Disk mp10 -SizeBytes 8GB } | Should -Throw '*bind or device mount*'
            { Resize-ProxmoxContainerDisk -VMId 200 -Connection $connection -Disk mp4 -SizeBytes 8GB } | Should -Throw '*has no disk named mp4*'
            { Resize-ProxmoxContainerDisk -VMId 200 -Connection $connection -Disk scsi0 -SizeBytes 8GB } | Should -Throw
            $requests.Count | Should -Be 0
        }
    }

    Context 'Move-ProxmoxContainer' {
        It 'restart-migrates a running container' {
            $script:status = 'running'

            Move-ProxmoxContainer -VMId 200 -Connection $connection -DestinationHost pve02 -DestinationStorage local-zfs | Should -Be 'UPID:pve01:task'

            $requests[0].Method | Should -Be 'Post'
            $requests[0].Path | Should -Be '/nodes/pve01/lxc/200/migrate'
            $requests[0].Body.target | Should -Be 'pve02'
            $requests[0].Body.restart | Should -BeTrue
            $requests[0].Body['target-storage'] | Should -Be 'local-zfs'
            $requests[0].Body.ContainsKey('online') | Should -BeFalse
        }

        It 'migrates a stopped container offline and waits with -Wait' {
            Move-ProxmoxContainer -VMId 200 -Connection $connection -DestinationNode pve02 -Wait | Out-Null

            $requests[0].Body.ContainsKey('restart') | Should -BeFalse
            $requests[0].Body.ContainsKey('target-storage') | Should -BeFalse
            Should -Invoke Wait-ProxmoxTaskInternal -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $TimeoutSeconds -eq 3600 -and $Node -eq 'pve01' }
        }

        It 'refuses to move a container to the node it is on' {
            { Move-ProxmoxContainer -VMId 200 -Connection $connection -DestinationNode pve01 } | Should -Throw '*already on node*'
            $requests.Count | Should -Be 0
        }
    }

    Context 'Move-ProxmoxContainerStorage' {
        It 'moves every volume not already on the destination, waiting between moves' {
            $script:config.mp1 = 'local-zfs:subvol-200-disk-2,mp=/cache,size=2G'

            $results = @(Move-ProxmoxContainerStorage -VMId 200 -Connection $connection -DestinationStorage local-zfs)

            $requests.Path | Should -Be @('/nodes/pve01/lxc/200/move_volume', '/nodes/pve01/lxc/200/move_volume')
            $requests.Body.volume | Should -Be @('rootfs', 'mp0')
            $requests[0].Body.storage | Should -Be 'local-zfs'
            $requests[0].Body.delete | Should -BeTrue
            $results.Count | Should -Be 2
            Should -Invoke Wait-ProxmoxTaskInternal -ModuleName PSProxmox -Times 2 -Exactly
        }

        It 'moves one volume with -Disk, keeping the source with -KeepSource' {
            Move-ProxmoxContainerStorage -VMId 200 -Connection $connection -DestinationStorage local-zfs -Disk mp0 -KeepSource | Should -Be 'UPID:pve01:task'

            $requests.Body.volume | Should -Be 'mp0'
            $requests[0].Body.delete | Should -BeFalse
            Should -Invoke Wait-ProxmoxTaskInternal -ModuleName PSProxmox -Times 0 -Exactly
        }

        It 'does nothing when the volumes are already there, and refuses running containers and missing disks' {
            Move-ProxmoxContainerStorage -VMId 200 -Connection $connection -DestinationStorage local-lvm | Should -BeNullOrEmpty
            { Move-ProxmoxContainerStorage -VMId 200 -Connection $connection -DestinationStorage local-zfs -Disk mp10 } | Should -Throw '*no volume at mp10*'
            $script:status = 'running'
            { Move-ProxmoxContainerStorage -VMId 200 -Connection $connection -DestinationStorage local-zfs } | Should -Throw '*is running*'
            $requests.Count | Should -Be 0
        }
    }
}

Describe 'Copy-ProxmoxContainer and ConvertTo-ProxmoxContainerTemplate' {
    BeforeEach {
        $script:requests = [System.Collections.Generic.List[object]]::new()
        Mock Get-ProxmoxNextVMId -ModuleName PSProxmox { 300 }
        Mock Wait-ProxmoxTaskInternal -ModuleName PSProxmox { [pscustomobject]@{ exitstatus = 'OK' } }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @([pscustomobject]@{ vmid = 250; type = 'lxc' })
        } -ParameterFilter { $Path -eq '/cluster/resources' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            $script:requests.Add([pscustomobject]@{ Method = $Method; Path = $Path; Body = $Body })
            if ($Path -like '*/clone') { 'UPID:pve01:clone' }
        } -ParameterFilter { $Method -eq 'Post' }
    }

    It 'clones to the next free ID and returns an object for Get-ProxmoxContainer' {
        $result = Copy-ProxmoxContainer -VMId 200 -Name ct02 -Connection $connection

        $requests[0].Path | Should -Be '/nodes/pve01/lxc/200/clone'
        $requests[0].Body.newid | Should -Be 300
        $requests[0].Body.hostname | Should -Be 'ct02'
        $requests[0].Body.ContainsKey('full') | Should -BeFalse
        $requests[0].Body.ContainsKey('target') | Should -BeFalse
        $result.PSObject.TypeNames | Should -Contain 'PSProxmox.ContainerCreateResult'
        $result.VMId | Should -Be 300
        $result.Name | Should -Be 'ct02'
        $result.Node | Should -Be 'pve01'
        $result.SourceVMId | Should -Be 200
        $result.UPID | Should -Be 'UPID:pve01:clone'
        $result.Connection | Should -Be 'test'
    }

    It 'makes a full clone on another storage and node, and waits' {
        $result = [pscustomobject]@{ VMId = 200; Node = 'pve01' } |
            Copy-ProxmoxContainer -Name ct03 -NewVMId 301 -Storage local-zfs -DestinationNode pve02 -Description 'Copy' -Wait -Connection $connection

        $requests[0].Body.newid | Should -Be 301
        $requests[0].Body.full | Should -BeTrue
        $requests[0].Body.storage | Should -Be 'local-zfs'
        $requests[0].Body.target | Should -Be 'pve02'
        $requests[0].Body.description | Should -Be 'Copy'
        $result.Node | Should -Be 'pve02'
        $result.Task.exitstatus | Should -Be 'OK'
        Should -Invoke Wait-ProxmoxTaskInternal -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Node -eq 'pve01' -and $UPID -eq 'UPID:pve01:clone' }
    }

    It 'sends full=1 with -FullClone and refuses a VMId in use' {
        Copy-ProxmoxContainer -VMId 200 -Name ct02 -FullClone -Connection $connection | Out-Null
        $requests[0].Body.full | Should -BeTrue

        { Copy-ProxmoxContainer -VMId 200 -Name ct02 -NewVMId 250 -Connection $connection } | Should -Throw '*already in use*'
        $requests.Count | Should -Be 1
    }

    It 'converts a container to a template' {
        ConvertTo-ProxmoxContainerTemplate -VMId 200 -Connection $connection -Confirm:$false | Should -BeNullOrEmpty

        $requests[0].Method | Should -Be 'Post'
        $requests[0].Path | Should -Be '/nodes/pve01/lxc/200/template'
    }
}

Describe 'Unlock-ProxmoxVM and Unlock-ProxmoxContainer' {
    BeforeEach {
        $script:requests = [System.Collections.Generic.List[object]]::new()
        $script:lock = 'backup'
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            [pscustomobject]@{ name = 'guest'; lock = $script:lock }
        } -ParameterFilter { $Method -eq 'Get' -and $Path -like '*/config' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            $script:requests.Add([pscustomobject]@{ Method = $Method; Path = $Path; Body = $Body })
        } -ParameterFilter { $Method -eq 'Put' }
    }

    It 'removes a VM lock with skiplock' {
        Unlock-ProxmoxVM -VMId 101 -Connection $connection -Confirm:$false

        $requests[0].Path | Should -Be '/nodes/pve01/qemu/101/config'
        $requests[0].Body.delete | Should -Be 'lock'
        $requests[0].Body.skiplock | Should -BeTrue
    }

    It 'removes a container lock without skiplock, which the container API does not accept' {
        Unlock-ProxmoxContainer -VMId 200 -Connection $connection -Confirm:$false

        $requests[0].Path | Should -Be '/nodes/pve01/lxc/200/config'
        $requests[0].Body.delete | Should -Be 'lock'
        $requests[0].Body.ContainsKey('skiplock') | Should -BeFalse
    }

    It 'explains pct unlock when Proxmox refuses to unlock a container' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { throw 'Proxmox API request failed: CT is locked (backup)' } -ParameterFilter { $Method -eq 'Put' }

        { Unlock-ProxmoxContainer -VMId 200 -Connection $connection -Confirm:$false } | Should -Throw "*pct unlock 200*CT is locked (backup)*"
    }

    It '<Command> does nothing when there is no lock' -ForEach @(
        @{ Command = 'Unlock-ProxmoxVM' }
        @{ Command = 'Unlock-ProxmoxContainer' }
    ) {
        $script:lock = $null

        & $Command -VMId 200 -Connection $connection -Confirm:$false

        $requests.Count | Should -Be 0
    }

    It 'changes nothing with -WhatIf' {
        Unlock-ProxmoxVM -VMId 101 -Connection $connection -WhatIf

        $requests.Count | Should -Be 0
    }
}
