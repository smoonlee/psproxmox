BeforeAll {
    Import-Module "$PSScriptRoot/../PSProxmox.psd1" -Force
}

Describe 'PSProxmox module' {
    It 'exports the expected public commands' {
        $commands = Get-Command -Module PSProxmox | Select-Object -ExpandProperty Name
        $commands | Should -Contain 'Connect-ProxmoxServer'
        $commands | Should -Contain 'New-ProxmoxVM'
        $commands | Should -Contain 'Add-ProxmoxVMNetworkAdapter'
        $commands | Should -Contain 'Wait-ProxmoxTask'
    }

    It 'creates and returns named API token connections' {
        $secret = ConvertTo-SecureString 'token-secret' -AsPlainText -Force
        $connection = Connect-ProxmoxServer -Server 'pve.example.test' -ApiTokenId 'root@pam!automation' -ApiTokenSecret $secret -Name 'lab' -DefaultNode 'pve01' -SkipCertificateCheck

        $connection.Id | Should -Be 'lab'
        $connection.BaseUri | Should -Be 'https://pve.example.test:8006/api2/json'
        (Get-ProxmoxConnection -Name 'lab').DefaultNode | Should -Be 'pve01'
    }
}

Describe 'Network adapter formatting' {
    BeforeAll {
        InModuleScope PSProxmox {
            $script:formattedAdapter = Format-ProxmoxNetworkAdapter -Model VirtIO -Bridge vmbr1 -VlanId 20 -Firewall -Mtu 9000 -Trunks 10,20,30
            $script:parsedAdapter = ConvertFrom-ProxmoxNetworkAdapter -Name net0 -Value $script:formattedAdapter
        }
    }

    It 'formats VLAN and bridge configuration for Proxmox' {
        InModuleScope PSProxmox {
            $script:formattedAdapter | Should -Be 'virtio,bridge=vmbr1,tag=20,firewall=1,mtu=9000,trunks=10;20;30'
        }
    }

    It 'parses Proxmox NIC configuration into objects' {
        InModuleScope PSProxmox {
            $script:parsedAdapter.Name | Should -Be 'net0'
            $script:parsedAdapter.Bridge | Should -Be 'vmbr1'
            $script:parsedAdapter.VlanId | Should -Be 20
            $script:parsedAdapter.Trunks | Should -Be @(10, 20, 30)
        }
    }
}

Describe 'VMID allocation' {
    It 'uses the Proxmox nextid endpoint when it returns a value' {
        InModuleScope PSProxmox {
            Mock Invoke-ProxmoxApiRequest { 108 } -ParameterFilter { $Path -eq '/cluster/nextid' }
            Get-ProxmoxNextVMId -Connection ([pscustomobject]@{}) | Should -Be 108
        }
    }

    It 'falls back to max existing VMID plus one' {
        InModuleScope PSProxmox {
            Mock Invoke-ProxmoxApiRequest {
                if ($Path -eq '/cluster/nextid') { throw 'not supported' }
                @(
                    [pscustomobject]@{ vmid = 101 },
                    [pscustomobject]@{ vmid = 205 }
                )
            }
            Get-ProxmoxNextVMId -Connection ([pscustomobject]@{}) | Should -Be 206
        }
    }
}
