BeforeAll {
    Import-Module "$PSScriptRoot/../PSProxmox.psd1" -Force

    $script:connection = [pscustomobject]@{
        PSTypeName = 'PSProxmox.Connection'
        Id = 'test'
        DefaultNode = 'pve01'
    }
}

Describe 'VM network adapter commands' {
    BeforeEach {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { 'UPID:pve01:task' }
    }

    It 'returns one object per netN entry in the VM config' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            [pscustomobject]@{
                name = 'vm101'
                net0 = 'virtio=BC:24:11:AA:BB:CC,bridge=vmbr0,firewall=1'
                net1 = 'e1000,bridge=vmbr1,tag=30,link_down=1'
                scsi0 = 'local-lvm:vm-101-disk-0'
            }
        }

        $adapters = @(Get-ProxmoxVMNetworkAdapter -VMId 101 -Connection $connection)

        $adapters.Count | Should -Be 2
        $adapters[0].Model | Should -Be 'virtio'
        $adapters[0].MacAddress | Should -Be 'BC:24:11:AA:BB:CC'
        $adapters[0].Firewall | Should -BeTrue
        $adapters[1].VlanId | Should -Be 30
        $adapters[1].LinkDown | Should -BeTrue
    }

    It 'reads adapters for every VM piped in' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { [pscustomobject]@{ net0 = 'virtio,bridge=vmbr0' } }

        $adapters = @([pscustomobject]@{ VMId = 101 }, [pscustomobject]@{ VMId = 102 }) |
            Get-ProxmoxVMNetworkAdapter -Connection $connection

        @($adapters).Count | Should -Be 2
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Path -eq '/nodes/pve01/qemu/102/config' }
    }

    It 'Add-ProxmoxVMNetworkAdapter writes a new adapter to the VM config' {
        Add-ProxmoxVMNetworkAdapter -VMId 101 -Connection $connection -Index 1 -Bridge vmbr1 -VlanId 40 -Mtu 1500 | Should -Be 'UPID:pve01:task'

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Put' -and $Path -eq '/nodes/pve01/qemu/101/config' -and $Body.net1 -eq 'virtio,bridge=vmbr1,tag=40,mtu=1500'
        }
    }

    It 'Set-ProxmoxVMNetworkAdapter changes only the given settings, keeping the MAC address and other options' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            [pscustomobject]@{ net2 = 'e1000=BC:24:11:00:00:02,bridge=vmbr1,tag=20,queues=4,mtu=9000' }
        } -ParameterFilter { $Method -eq 'Get' }

        Set-ProxmoxVMNetworkAdapter -VMId 101 -Connection $connection -Index 2 -Firewall -Mtu 0 | Out-Null

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Put' -and $Body.net2 -eq 'e1000=BC:24:11:00:00:02,bridge=vmbr1,tag=20,firewall=1,queues=4'
        }
    }

    It 'Set-ProxmoxVMNetworkAdapter refuses an adapter that does not exist' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { [pscustomobject]@{ net0 = 'virtio,bridge=vmbr0' } } -ParameterFilter { $Method -eq 'Get' }

        { Set-ProxmoxVMNetworkAdapter -VMId 101 -Connection $connection -Index 5 -Firewall } | Should -Throw '*has no network adapter net5*'
    }

    It 'removes an adapter by deleting its config key' {
        Remove-ProxmoxVMNetworkAdapter -VMId 101 -Connection $connection -Index 3 -Confirm:$false | Out-Null

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Put' -and $Body.delete -eq 'net3'
        }
    }

    It 'rejects indexes outside net0-net31' {
        { Add-ProxmoxVMNetworkAdapter -VMId 101 -Connection $connection -Index 32 } | Should -Throw
    }
}

Describe 'Network adapter string conversion' {
    It 'round-trips every supported option' {
        InModuleScope PSProxmox {
            $value = Format-ProxmoxNetworkAdapter -Model VMXNET3 -Bridge vmbr2 -MacAddress 'BC:24:11:00:00:01' -VlanId 0 -RateLimitMbps 12.5 -LinkDown
            $value | Should -Be 'vmxnet3=BC:24:11:00:00:01,bridge=vmbr2,tag=0,rate=12.5,link_down=1'

            $adapter = ConvertFrom-ProxmoxNetworkAdapter -Name net4 -Value $value
            $adapter.Model | Should -Be 'vmxnet3'
            $adapter.MacAddress | Should -Be 'BC:24:11:00:00:01'
            $adapter.VlanId | Should -Be 0
            $adapter.RateLimitMbps | Should -Be 12.5
            $adapter.LinkDown | Should -BeTrue
            $adapter.Raw | Should -Be $value
        }
    }
}
