BeforeAll {
    Import-Module "$PSScriptRoot/../PSProxmox.psd1" -Force
}

Describe 'PSProxmox module' {
    It 'exports the expected public commands' {
        $commands = Get-Command -Module PSProxmox | Select-Object -ExpandProperty Name
        $commands | Should -Contain 'Connect-ProxmoxServer'
        $commands | Should -Contain 'Get-ProxmoxNode'
        $commands | Should -Contain 'Get-ProxmoxStorage'
        $commands | Should -Contain 'Get-ProxmoxISO'
        $commands | Should -Contain 'Get-ProxmoxNetworkBridge'
        $commands | Should -Contain 'New-ProxmoxVM'
        $commands | Should -Contain 'Add-ProxmoxVMNetworkAdapter'
        $commands | Should -Contain 'Wait-ProxmoxTask'
    }

    It 'reports exported commands in module metadata' {
        $module = Get-Module PSProxmox
        $module.ExportedCommands.Count | Should -BeGreaterThan 0
        $module.ExportedCommands.Keys | Should -Contain 'New-ProxmoxVM'
    }

    It 'reports exported commands through the module manifest' {
        $manifest = Test-ModuleManifest "$PSScriptRoot/../PSProxmox.psd1"
        $manifest.ExportedCommands.Count | Should -BeGreaterThan 0
        $manifest.ExportedCommands.Keys | Should -Contain 'Connect-ProxmoxServer'
    }

    It 'creates and returns named API token connections' {
        $secret = ConvertTo-SecureString 'token-secret' -AsPlainText -Force
        $connection = Connect-ProxmoxServer -Server 'pve.example.test' -ApiTokenId 'root@pam!automation' -ApiTokenSecret $secret -Name 'lab' -DefaultNode 'pve01' -SkipCertificateCheck

        $connection.Id | Should -Be 'lab'
        $connection.BaseUri | Should -Be 'https://pve.example.test:8006/api2/json'
        (Get-ProxmoxConnection -Name 'lab').DefaultNode | Should -Be 'pve01'
    }

    It 'unwraps SecureString values from a saved API token secret' {
        InModuleScope PSProxmox {
            Mock Get-ProxmoxSecret {
                @{
                    ApiTokenId = ConvertTo-SecureString 'root@pam!automation' -AsPlainText -Force
                    ApiTokenSecret = ConvertTo-SecureString 'token-secret' -AsPlainText -Force
                }
            }
            Mock Get-ProxmoxSecretInfo { $null }

            $connection = Connect-ProxmoxServer -Server 'pve.example.test' -CredentialName 'lab-token' -Name 'saved'

            $connection.ApiTokenId | Should -Be 'root@pam!automation'
            ConvertTo-ProxmoxPlainText -SecureString $connection.ApiTokenSecret | Should -Be 'token-secret'
        }
    }

    It 'removes a saved credential from the vault that holds it' {
        InModuleScope PSProxmox {
            foreach ($command in 'Get-SecretInfo', 'Remove-Secret') {
                if (-not (Get-Command $command -ErrorAction SilentlyContinue)) {
                    New-Item -Path "Function:\global:$command" -Value { param($Name, $Vault) } | Out-Null
                }
            }
            Mock Get-Module { [pscustomobject]@{ Name = 'Microsoft.PowerShell.SecretManagement' } } -ParameterFilter { $ListAvailable }
            Mock Import-Module {} -ParameterFilter { $Name -eq 'Microsoft.PowerShell.SecretManagement' }
            Mock Get-SecretInfo { [pscustomobject]@{ Name = 'lab-token'; VaultName = 'LocalStore' } }
            Mock Remove-Secret {}

            Remove-ProxmoxCredential -Name 'lab-token'

            Should -Invoke Remove-Secret -Times 1 -Exactly -ParameterFilter { $Name -eq 'lab-token' -and $Vault -eq 'LocalStore' }
        }
    }

    It 'redacts the API token secret from request errors' {
        InModuleScope PSProxmox {
            Mock Invoke-RestMethod { throw "bad header PVEAPIToken=$($Headers.Authorization)" }
            $connection = [pscustomobject]@{
                BaseUri = 'https://pve.example.test:8006/api2/json'
                ApiTokenId = 'root@pam!automation'
                ApiTokenSecret = ConvertTo-SecureString 'super-secret-value' -AsPlainText -Force
                Session = $null
                SkipCertificateCheck = $false
            }

            $message = try { Invoke-ProxmoxApiRequest -Connection $connection -Method Get -Path '/nodes' } catch { $_.Exception.Message }

            $message | Should -Not -Match 'super-secret-value'
            $message | Should -Match '\*\*\*'
        }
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

Describe 'Disk formatting' {
    It 'formats a Proxmox disk definition' {
        InModuleScope PSProxmox {
            Format-ProxmoxDisk -Storage local-lvm -SizeGB 32 -Format Qcow2 -SSD -Discard |
                Should -Be 'local-lvm:32,format=qcow2,ssd=1,discard=on'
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

    It 'detects when a VMID is already in use' {
        InModuleScope PSProxmox {
            Mock Invoke-ProxmoxApiRequest {
                @(
                    [pscustomobject]@{ vmid = 101 },
                    [pscustomobject]@{ vmid = 205 }
                )
            }

            Test-ProxmoxVMIdAvailable -Connection ([pscustomobject]@{}) -VMId 205 | Should -BeFalse
            Test-ProxmoxVMIdAvailable -Connection ([pscustomobject]@{}) -VMId 206 | Should -BeTrue
        }
    }
}

Describe 'VM creation payloads' {
    It 'creates ISO and cloud-init configuration in the VM create body' {
        InModuleScope PSProxmox {
            $connection = [pscustomobject]@{
                PSTypeName = 'PSProxmox.Connection'
                Id = 'test'
                DefaultNode = 'pve01'
            }
            $script:createBody = $null

            Mock Test-ProxmoxVMIdAvailable { $true }
            Mock Invoke-ProxmoxApiRequest {
                $script:createBody = $Body
                'UPID:pve01:00000001'
            } -ParameterFilter { $Path -eq '/nodes/pve01/qemu' }

            New-ProxmoxVM `
                -Connection $connection `
                -Node pve01 `
                -VMId 300 `
                -Name ubuntu01 `
                -Storage local-lvm `
                -DiskGB 32 `
                -DiskFormat Qcow2 `
                -Iso 'local:iso/ubuntu.iso' `
                -CloudInit `
                -CloudInitUser simon `
                -IPAddress 'dhcp' `
                -QemuGuestAgent |
                Out-Null

            $script:createBody.vmid | Should -Be 300
            $script:createBody.scsi0 | Should -Be 'local-lvm:32,format=qcow2'
            $script:createBody.ide2 | Should -Be 'local:iso/ubuntu.iso,media=cdrom'
            $script:createBody.ide3 | Should -Be 'local-lvm:cloudinit'
            $script:createBody.ciuser | Should -Be 'simon'
            $script:createBody.ipconfig0 | Should -Be 'ip=dhcp'
            $script:createBody.agent | Should -Be 1
        }
    }
}
