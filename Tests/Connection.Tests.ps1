BeforeAll {
    Import-Module "$PSScriptRoot/../PSProxmox.psd1" -Force
}

Describe 'Connection management' {
    BeforeEach {
        InModuleScope PSProxmox {
            $script:ProxmoxConnections.Clear()
            $script:DefaultProxmoxConnectionId = $null
        }
        $secret = ConvertTo-SecureString 'token-secret' -AsPlainText -Force
        $tokenParameters = @{ ApiTokenId = 'root@pam!test'; ApiTokenSecret = $secret }
    }

    It 'normalises the server URI and honours a custom port' {
        $connection = Connect-ProxmoxServer -Server 'https://PVE01.example.test' -Port 443 @tokenParameters

        $connection.Server | Should -Be 'PVE01.example.test'
        $connection.BaseUri | Should -Be 'https://pve01.example.test/api2/json'
        $connection.Id | Should -Be 'pve01.example.test'
    }

    It 'makes the first connection the default and keeps it for later connections' {
        Connect-ProxmoxServer -Server 'one.test' -Name one @tokenParameters | Out-Null
        Connect-ProxmoxServer -Server 'two.test' -Name two @tokenParameters | Out-Null

        InModuleScope PSProxmox { (Resolve-ProxmoxConnection).Id } | Should -Be 'one'
    }

    It 'switches the default connection with -Default' {
        Connect-ProxmoxServer -Server 'one.test' -Name one @tokenParameters | Out-Null
        Connect-ProxmoxServer -Server 'two.test' -Name two -Default @tokenParameters | Out-Null

        InModuleScope PSProxmox { (Resolve-ProxmoxConnection).Id } | Should -Be 'two'
    }

    It 'resolves a connection by name' {
        Connect-ProxmoxServer -Server 'one.test' -Name one @tokenParameters | Out-Null
        Connect-ProxmoxServer -Server 'two.test' -Name two @tokenParameters | Out-Null

        InModuleScope PSProxmox { (Resolve-ProxmoxConnection -Connection 'two').Server } | Should -Be 'two.test'
    }

    It 'throws for an unknown connection name' {
        { InModuleScope PSProxmox { Resolve-ProxmoxConnection -Connection 'missing' } } |
            Should -Throw "*Connection 'missing' was not found*"
    }

    It 'throws when no connection exists' {
        { Get-ProxmoxVM } | Should -Throw '*No default Proxmox connection*'
    }

    It 'lists connections and returns nothing for an unknown name' {
        Connect-ProxmoxServer -Server 'one.test' -Name one @tokenParameters | Out-Null
        Connect-ProxmoxServer -Server 'two.test' -Name two @tokenParameters | Out-Null

        @(Get-ProxmoxConnection).Count | Should -Be 2
        Get-ProxmoxConnection -Name 'missing' | Should -BeNullOrEmpty
    }

    It 'removes a connection and promotes the remaining one to default' {
        Connect-ProxmoxServer -Server 'one.test' -Name one @tokenParameters | Out-Null
        Connect-ProxmoxServer -Server 'two.test' -Name two @tokenParameters | Out-Null

        Disconnect-ProxmoxServer -Connection 'one'

        Get-ProxmoxConnection -Name 'one' | Should -BeNullOrEmpty
        InModuleScope PSProxmox { (Resolve-ProxmoxConnection).Id } | Should -Be 'two'
    }

    It 'disconnects every connection piped from Get-ProxmoxConnection' {
        'one', 'two', 'three' | ForEach-Object { Connect-ProxmoxServer -Server "$_.test" -Name $_ @tokenParameters | Out-Null }

        Get-ProxmoxConnection | Disconnect-ProxmoxServer

        Get-ProxmoxConnection | Should -BeNullOrEmpty
    }

    It 'logs in immediately when connecting with a PSCredential' {
        Mock Invoke-ProxmoxLogin {} -ModuleName PSProxmox
        $credential = [pscredential]::new('root@pam', (ConvertTo-SecureString 'pw' -AsPlainText -Force))

        Connect-ProxmoxServer -Server 'one.test' -Credential $credential | Out-Null

        Should -Invoke Invoke-ProxmoxLogin -ModuleName PSProxmox -Times 1 -Exactly
    }

    It 'rejects a saved secret that is neither a credential nor an API token' {
        Mock Get-ProxmoxSecret { @{ Unexpected = 'value' } } -ModuleName PSProxmox

        { Connect-ProxmoxServer -Server 'one.test' -CredentialName 'bad' } |
            Should -Throw "*must be a PSCredential or an object with ApiTokenId and ApiTokenSecret*"
    }
}

Describe 'Node resolution' {
    It 'prefers an explicit node, then the connection default' {
        InModuleScope PSProxmox {
            $connection = [pscustomobject]@{ DefaultNode = 'pve01' }
            Resolve-ProxmoxNode -Node 'pve02' -Connection $connection | Should -Be 'pve02'
            Resolve-ProxmoxNode -Connection $connection | Should -Be 'pve01'
        }
    }

    It 'throws when no node can be determined' {
        InModuleScope PSProxmox {
            { Resolve-ProxmoxNode -Connection ([pscustomobject]@{ DefaultNode = $null }) } |
                Should -Throw '*A Proxmox node is required*'
        }
    }
}
