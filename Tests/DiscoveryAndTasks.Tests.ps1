BeforeAll {
    Import-Module "$PSScriptRoot/../PSProxmox.psd1" -Force

    $script:connection = [pscustomobject]@{
        PSTypeName = 'PSProxmox.Connection'
        Id = 'test'
        DefaultNode = 'pve01'
    }
}

Describe 'Discovery commands' {
    It 'Get-ProxmoxNode returns Get-VMHost style objects and filters by name' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @(
                [pscustomobject]@{ node = 'pve02'; status = 'offline' }
                [pscustomobject]@{ node = 'pve01'; status = 'online'; cpu = 0.125; maxcpu = 16; mem = 24GB; maxmem = 64GB; uptime = 90061 }
            )
        } -ParameterFilter { $Path -eq '/nodes' }

        $nodes = @(Get-ProxmoxNode -Connection $connection)
        $nodes.Name | Should -Be @('pve01', 'pve02')
        $nodes[0].PSObject.TypeNames | Should -Contain 'PSProxmox.Node'
        $nodes[0].Status | Should -Be 'Online'
        $nodes[0].CPUUsage | Should -Be 13
        $nodes[0].LogicalProcessorCount | Should -Be 16
        $nodes[0].MemoryCapacity | Should -Be 64GB
        $nodes[0].MemoryUsed | Should -Be 24GB
        $nodes[0].Uptime | Should -Be ([timespan]'1.01:01:01')
        $nodes[1].Status | Should -Be 'Offline'

        (Get-ProxmoxNode -Connection $connection -Name 'pve0[2]').Name | Should -Be 'pve02'
    }

    It 'Get-ProxmoxNode output pipes into Get-ProxmoxVM by node' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { @([pscustomobject]@{ node = 'pve02'; status = 'online' }) } -ParameterFilter { $Path -eq '/nodes' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @([pscustomobject]@{ type = 'qemu'; vmid = 101; node = 'pve01' }, [pscustomobject]@{ type = 'qemu'; vmid = 201; node = 'pve02' })
        } -ParameterFilter { $Path -eq '/cluster/resources' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { [pscustomobject]@{ name = 'vm' } } -ParameterFilter { $Path -like '/nodes/*/qemu/*' }

        (Get-ProxmoxNode -Connection $connection | Get-ProxmoxVM -Connection $connection).VMId | Should -Be 201
    }

    It 'Get-ProxmoxStorage uses the cluster endpoint without -Node' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { @() }

        Get-ProxmoxStorage -Connection $connection | Out-Null

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Path -eq '/storage' }
    }

    It 'Get-ProxmoxStorage queries a node with a content filter and filters by name' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @([pscustomobject]@{ storage = 'local' }, [pscustomobject]@{ storage = 'local-lvm' })
        }

        $storage = Get-ProxmoxStorage -Connection $connection -Node pve01 -Content images -Name local-lvm

        $storage.storage | Should -Be 'local-lvm'
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -ParameterFilter {
            $Path -eq '/nodes/pve01/storage' -and $Query.content -eq 'images'
        }
    }

    It 'Get-ProxmoxISO lists ISO content and matches partial names' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @(
                [pscustomobject]@{ volid = 'local:iso/ubuntu-24.04.iso' }
                [pscustomobject]@{ volid = 'local:iso/debian-12.iso' }
            )
        }

        (Get-ProxmoxISO -Connection $connection -Name ubuntu).volid | Should -Be 'local:iso/ubuntu-24.04.iso'
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -ParameterFilter {
            $Path -eq '/nodes/pve01/storage/local/content' -and $Query.content -eq 'iso'
        }
    }

    It 'Get-ProxmoxNetworkBridge requests only bridges and filters by name' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @([pscustomobject]@{ iface = 'vmbr0' }, [pscustomobject]@{ iface = 'vmbr1' })
        } -ParameterFilter { $Path -like '*/network' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { @() } -ParameterFilter { $Path -eq '/cluster/resources' }

        (Get-ProxmoxNetworkBridge -Connection $connection -Name vmbr1).iface | Should -Be 'vmbr1'
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -ParameterFilter {
            $Path -eq '/nodes/pve01/network' -and $Query.type -eq 'bridge'
        }
    }

    It 'Get-ProxmoxNetworkBridge lists the MAC addresses of VMs and containers on each bridge' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @([pscustomobject]@{ iface = 'vmbr1'; active = 1 }, [pscustomobject]@{ iface = 'vmbr0'; active = 1; cidr = '10.0.0.2/24' })
        } -ParameterFilter { $Path -like '*/network' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @(
                [pscustomobject]@{ type = 'qemu'; vmid = 101; node = 'pve01'; name = 'web01' }
                [pscustomobject]@{ type = 'lxc'; vmid = 200; node = 'pve01'; name = 'ct01' }
                [pscustomobject]@{ type = 'qemu'; vmid = 301; node = 'pve02'; name = 'elsewhere' }
            )
        } -ParameterFilter { $Path -eq '/cluster/resources' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            [pscustomobject]@{ name = 'web01'; net0 = 'virtio=BC:24:11:00:00:01,bridge=vmbr0'; net1 = 'virtio=BC:24:11:00:00:02,bridge=vmbr1,tag=20' }
        } -ParameterFilter { $Path -eq '/nodes/pve01/qemu/101/config' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            [pscustomobject]@{ hostname = 'ct01'; net0 = 'name=eth0,bridge=vmbr0,hwaddr=BC:24:11:00:00:03,ip=dhcp,tag=30,type=veth' }
        } -ParameterFilter { $Path -eq '/nodes/pve01/lxc/200/config' }

        $bridges = @(Get-ProxmoxNetworkBridge -Connection $connection)

        $bridges.iface | Should -Be @('vmbr0', 'vmbr1')
        $bridges[0].PSObject.TypeNames | Should -Contain 'PSProxmox.NetworkBridge'
        $bridges[0].MacAddresses | Should -Be @('BC:24:11:00:00:01', 'BC:24:11:00:00:03')
        $bridges[0].VMNetworkAdapters[1].VMName | Should -Be 'ct01'
        $bridges[0].VMNetworkAdapters[1].GuestType | Should -Be 'Container'
        $bridges[0].VMNetworkAdapters[1].VlanId | Should -Be 30
        $bridges[1].MacAddresses | Should -Be @('BC:24:11:00:00:02')
        $bridges[1].VMNetworkAdapters[0].VlanId | Should -Be 20
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 0 -Exactly -ParameterFilter { $Path -like '*/301/*' }

        ($bridges[0] | Format-Table | Out-String) | Should -Match 'vmbr0\s+True\s+10\.0\.0\.2/24\s+BC:24:11:00:00:01, BC:24:11:00:00:03'
    }
}

Describe 'Task commands' {
    It 'Get-ProxmoxTask reads the task status endpoint' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { [pscustomobject]@{ status = 'running' } }

        (Get-ProxmoxTask -UPID 'UPID:pve01:1' -Connection $connection).status | Should -Be 'running'
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -ParameterFilter { $Path -eq '/nodes/pve01/tasks/UPID:pve01:1/status' }
    }

    It 'Wait-ProxmoxTask polls until the task stops successfully' {
        $script:polls = 0
        Mock Start-Sleep -ModuleName PSProxmox {}
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            $script:polls++
            if ($script:polls -lt 3) { [pscustomobject]@{ status = 'running' } }
            else { [pscustomobject]@{ status = 'stopped'; exitstatus = 'OK' } }
        }

        (Wait-ProxmoxTask -UPID 'UPID:pve01:1' -Connection $connection).exitstatus | Should -Be 'OK'
        $script:polls | Should -Be 3
        Should -Invoke Start-Sleep -ModuleName PSProxmox -Times 2 -Exactly
    }

    It 'Wait-ProxmoxTask throws when the task fails' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { [pscustomobject]@{ status = 'stopped'; exitstatus = 'storage full' } }

        { Wait-ProxmoxTask -UPID 'UPID:pve01:1' -Connection $connection } | Should -Throw "*failed with exit status 'storage full'*"
    }

    It 'Wait-ProxmoxTask throws after the timeout' {
        Mock Start-Sleep -ModuleName PSProxmox {}
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { [pscustomobject]@{ status = 'running' } }

        { Wait-ProxmoxTask -UPID 'UPID:pve01:1' -Connection $connection -TimeoutSeconds 0 } | Should -Throw '*Timed out waiting*'
    }
}
