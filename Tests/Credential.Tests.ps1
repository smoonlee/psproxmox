BeforeAll {
    Import-Module "$PSScriptRoot/../PSProxmox.psd1" -Force

    # CI doesn't install SecretManagement, so provide stand-ins that Pester can mock.
    foreach ($command in 'Get-SecretInfo', 'Set-Secret', 'Set-SecretInfo') {
        if (-not (Get-Command $command -ErrorAction SilentlyContinue)) {
            New-Item -Path "Function:\global:$command" -Value { param($Name, $Vault, $Secret, $Metadata) } | Out-Null
        }
    }
}

Describe 'Saved credential connection settings' {
    BeforeEach {
        InModuleScope PSProxmox {
            $script:ProxmoxConnections.Clear()
            $script:DefaultProxmoxConnectionId = $null
        }
        Mock Get-Module -ModuleName PSProxmox { [pscustomobject]@{ Name = 'Microsoft.PowerShell.SecretManagement' } } -ParameterFilter { $ListAvailable }
        Mock Import-Module -ModuleName PSProxmox {} -ParameterFilter { $Name -eq 'Microsoft.PowerShell.SecretManagement' }
        Mock Set-Secret -ModuleName PSProxmox {}
        Mock Set-SecretInfo -ModuleName PSProxmox {}

        $secret = ConvertTo-SecureString 'token-secret' -AsPlainText -Force
    }

    It 'saves server, port, node, and certificate settings as metadata' {
        Save-ProxmoxCredential -Name lab -ApiTokenId 'root@pam!t' -ApiTokenSecret $secret -Server 172.18.131.146 -Port 443 -DefaultNode pve -SkipCertificateCheck

        Should -Invoke Set-Secret -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Name -eq 'lab' -and
            $Metadata.Server -eq '172.18.131.146' -and
            $Metadata.Port -eq 443 -and
            $Metadata.DefaultNode -eq 'pve' -and
            $Metadata.SkipCertificateCheck -eq 1
        }
    }

    It 'saves no metadata when no connection settings are given' {
        Save-ProxmoxCredential -Name lab -ApiTokenId 'root@pam!t' -ApiTokenSecret $secret

        Should -Invoke Set-Secret -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $null -eq $Metadata }
    }

    It 'updates settings on an existing credential, keeping the ones not specified' {
        Mock Get-SecretInfo -ModuleName PSProxmox {
            [pscustomobject]@{ Name = 'lab'; VaultName = 'LocalStore'; Metadata = @{ Server = 'old.lab'; DefaultNode = 'pve'; SkipCertificateCheck = 1 } }
        }

        Set-ProxmoxCredential -Name lab -Server 172.18.131.146 -SkipCertificateCheck:$false

        Should -Invoke Set-SecretInfo -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Name -eq 'lab' -and
            $Vault -eq 'LocalStore' -and
            $Metadata.Server -eq '172.18.131.146' -and
            $Metadata.DefaultNode -eq 'pve' -and
            $Metadata.SkipCertificateCheck -eq 0
        }
    }

    It 'throws when updating a credential that does not exist' {
        Mock Get-SecretInfo -ModuleName PSProxmox {}

        { Set-ProxmoxCredential -Name missing -Server x } | Should -Throw "*'missing' was not found*"
    }

    It 'lists saved credentials with their connection settings' {
        Mock Get-SecretInfo -ModuleName PSProxmox {
            [pscustomobject]@{ Name = 'lab'; Type = 'Hashtable'; VaultName = 'LocalStore'; Metadata = @{ Server = '172.18.131.146'; DefaultNode = 'pve'; SkipCertificateCheck = 1 } }
            [pscustomobject]@{ Name = 'old'; Type = 'PSCredential'; VaultName = 'LocalStore'; Metadata = $null }
        }

        $saved = @(Get-ProxmoxCredential)

        $saved[0].Server | Should -Be '172.18.131.146'
        $saved[0].DefaultNode | Should -Be 'pve'
        $saved[0].SkipCertificateCheck | Should -BeTrue
        $saved[1].Server | Should -BeNullOrEmpty
        $saved[1].SkipCertificateCheck | Should -BeFalse
    }

    Context 'Connect-ProxmoxServer -CredentialName' {
        BeforeEach {
            Mock Get-ProxmoxSecret -ModuleName PSProxmox { @{ ApiTokenId = 'root@pam!t'; ApiTokenSecret = $secret } }
            Mock Get-ProxmoxSecretInfo -ModuleName PSProxmox {
                [pscustomobject]@{ Name = 'lab'; Metadata = @{ Server = '172.18.131.146'; Port = 8443; DefaultNode = 'pve'; SkipCertificateCheck = 1 } }
            }
        }

        It 'uses the saved server, port, node, and certificate setting' {
            $connection = Connect-ProxmoxServer -CredentialName lab

            $connection.BaseUri | Should -Be 'https://172.18.131.146:8443/api2/json'
            $connection.DefaultNode | Should -Be 'pve'
            $connection.SkipCertificateCheck | Should -BeTrue
        }

        It 'lets explicit parameters override saved settings' {
            $connection = Connect-ProxmoxServer -CredentialName lab -Server pve2.lab -Port 8006 -DefaultNode pve2 -SkipCertificateCheck:$false

            $connection.BaseUri | Should -Be 'https://pve2.lab:8006/api2/json'
            $connection.DefaultNode | Should -Be 'pve2'
            $connection.SkipCertificateCheck | Should -BeFalse
        }

        It 'requires -Server when none is saved' {
            Mock Get-ProxmoxSecretInfo -ModuleName PSProxmox { [pscustomobject]@{ Name = 'lab'; Metadata = @{} } }

            { Connect-ProxmoxServer -CredentialName lab } | Should -Throw "*has no server*Set-ProxmoxCredential*"
        }

        It 'still requires -Server when connecting without a saved credential' {
            (Get-Command Connect-ProxmoxServer).ParameterSets |
                Where-Object Name -In 'Credential', 'ApiToken' |
                ForEach-Object { ($_.Parameters | Where-Object Name -EQ 'Server').IsMandatory } |
                Should -Be @($true, $true)
        }
    }
}
