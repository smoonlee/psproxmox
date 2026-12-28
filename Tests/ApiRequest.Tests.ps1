BeforeAll {
    Import-Module "$PSScriptRoot/../PSProxmox.psd1" -Force
}

Describe 'Invoke-ProxmoxApiRequest' {
    BeforeAll {
        $script:tokenConnection = [pscustomobject]@{
            BaseUri = 'https://pve.test:8006/api2/json'
            ApiTokenId = 'root@pam!test'
            ApiTokenSecret = ConvertTo-SecureString 'abc-123' -AsPlainText -Force
            Session = $null
            SkipCertificateCheck = $true
            CsrfPreventionToken = $null
        }
    }

    BeforeEach {
        Mock Invoke-RestMethod -ModuleName PSProxmox {
            $script:lastRequest = [pscustomobject]@{
                Method = $Method
                Uri = $Uri
                Headers = $Headers
                Body = $Body
                SkipHeaderValidation = [bool] $SkipHeaderValidation
                SkipCertificateCheck = [bool] $SkipCertificateCheck
            }
            [pscustomobject]@{ data = @{ ok = $true } }
        }
    }

    It 'sends the API token header without .NET header validation' {
        InModuleScope PSProxmox -Parameters @{ Connection = $tokenConnection } {
            param($Connection)
            Invoke-ProxmoxApiRequest -Connection $Connection -Method Get -Path '/nodes' | Out-Null
        }

        $lastRequest.Headers.Authorization | Should -Be 'PVEAPIToken=root@pam!test=abc-123'
        $lastRequest.SkipHeaderValidation | Should -BeTrue
        $lastRequest.SkipCertificateCheck | Should -BeTrue
    }

    It 'builds the URI and escapes query values' {
        InModuleScope PSProxmox -Parameters @{ Connection = $tokenConnection } {
            param($Connection)
            Invoke-ProxmoxApiRequest -Connection $Connection -Method Get -Path 'nodes/pve01/storage' -Query @{ content = 'iso images'; skip = $null } | Out-Null
        }

        $lastRequest.Uri.AbsoluteUri | Should -Be 'https://pve.test:8006/api2/json/nodes/pve01/storage?content=iso%20images'
    }

    It 'unwraps the data envelope' {
        $result = InModuleScope PSProxmox -Parameters @{ Connection = $tokenConnection } {
            param($Connection)
            Invoke-ProxmoxApiRequest -Connection $Connection -Method Get -Path '/version'
        }

        $result.ok | Should -BeTrue
    }

    It 'adds the CSRF token to writes made with a ticket session' {
        $ticketConnection = [pscustomobject]@{
            BaseUri = 'https://pve.test:8006/api2/json'
            ApiTokenId = $null
            Session = $null
            SkipCertificateCheck = $false
            CsrfPreventionToken = 'csrf-value'
        }

        InModuleScope PSProxmox -Parameters @{ Connection = $ticketConnection } {
            param($Connection)
            Invoke-ProxmoxApiRequest -Connection $Connection -Method Post -Path '/nodes/pve01/qemu/100/status/start' | Out-Null
        }

        $lastRequest.Headers.CSRFPreventionToken | Should -Be 'csrf-value'
        $lastRequest.Headers.ContainsKey('Authorization') | Should -BeFalse
    }
}

Describe 'ConvertTo-ProxmoxFormBody' {
    It 'converts booleans to 0/1, joins arrays, and drops nulls' {
        InModuleScope PSProxmox {
            $body = ConvertTo-ProxmoxFormBody -Body @{
                start = $true
                full = $false
                tags = @('a', 'b')
                description = $null
                name = 'vm01'
            }

            $body.start | Should -Be 1
            $body.full | Should -Be 0
            $body.tags | Should -Be 'a,b'
            $body.ContainsKey('description') | Should -BeFalse
            $body.name | Should -Be 'vm01'
        }
    }
}

Describe 'Invoke-ProxmoxLogin' {
    It 'renews a ticket that is close to expiry before sending a request' {
        InModuleScope PSProxmox {
            Mock Invoke-ProxmoxLogin { $Connection.TicketIssuedAt = [datetime]::UtcNow }
            Mock Invoke-RestMethod { [pscustomobject]@{ data = 'ok' } }
            $connection = New-ProxmoxConnection -Server 'pve.test' -Credential ([pscredential]::new('root@pam', (ConvertTo-SecureString 'pw' -AsPlainText -Force)))
            $connection.CsrfPreventionToken = 'csrf'

            $connection.TicketIssuedAt = [datetime]::UtcNow.AddMinutes(-30)
            Invoke-ProxmoxApiRequest -Connection $connection -Method Get -Path '/version' | Out-Null
            Should -Invoke Invoke-ProxmoxLogin -Times 0 -Exactly

            $connection.TicketIssuedAt = [datetime]::UtcNow.AddMinutes(-100)
            Invoke-ProxmoxApiRequest -Connection $connection -Method Get -Path '/version' | Out-Null
            Should -Invoke Invoke-ProxmoxLogin -Times 1 -Exactly
        }
    }

    It 'logs in again and retries once when a ticket is rejected with 401' {
        InModuleScope PSProxmox {
            $script:calls = 0
            Mock Invoke-ProxmoxLogin {}
            Mock Invoke-RestMethod {
                $script:calls++
                if ($script:calls -eq 1) {
                    $response = [System.Net.Http.HttpResponseMessage]::new([System.Net.HttpStatusCode]::Unauthorized)
                    throw [Microsoft.PowerShell.Commands.HttpResponseException]::new('401 No ticket', $response)
                }
                [pscustomobject]@{ data = 'ok' }
            }
            $connection = New-ProxmoxConnection -Server 'pve.test' -Credential ([pscredential]::new('root@pam', (ConvertTo-SecureString 'pw' -AsPlainText -Force)))
            $connection.CsrfPreventionToken = 'csrf'
            $connection.TicketIssuedAt = [datetime]::UtcNow

            Invoke-ProxmoxApiRequest -Connection $connection -Method Get -Path '/version' | Should -Be 'ok'
            $script:calls | Should -Be 2
            Should -Invoke Invoke-ProxmoxLogin -Times 1 -Exactly
        }
    }

    It 'retries reads, but not changes, when the proxy returns HTTP 596' {
        InModuleScope PSProxmox {
            $script:calls = 0
            Mock Start-Sleep {}
            Mock Invoke-RestMethod {
                $script:calls++
                if ($script:calls -lt 3) {
                    $response = [System.Net.Http.HttpResponseMessage]::new([enum]::ToObject([System.Net.HttpStatusCode], 596))
                    throw [Microsoft.PowerShell.Commands.HttpResponseException]::new('596 Broken pipe', $response)
                }
                [pscustomobject]@{ data = 'ok' }
            }
            $token = New-ProxmoxConnection -Server 'pve.test' -ApiTokenId 'root@pam!t' -ApiTokenSecret (ConvertTo-SecureString 'secret-value' -AsPlainText -Force)

            Invoke-ProxmoxApiRequest -Connection $token -Method Get -Path '/nodes/pve/tasks/x/status' | Should -Be 'ok'
            $script:calls | Should -Be 3

            $script:calls = 0
            { Invoke-ProxmoxApiRequest -Connection $token -Method Post -Path '/nodes/pve/qemu/101/status/start' } | Should -Throw '*596*'
            $script:calls | Should -Be 1
        }
    }

    It 'gives up on reads after two retries' {
        InModuleScope PSProxmox {
            Mock Start-Sleep {}
            Mock Invoke-RestMethod {
                $response = [System.Net.Http.HttpResponseMessage]::new([enum]::ToObject([System.Net.HttpStatusCode], 596))
                throw [Microsoft.PowerShell.Commands.HttpResponseException]::new('596 Broken pipe', $response)
            }
            $token = New-ProxmoxConnection -Server 'pve.test' -ApiTokenId 'root@pam!t' -ApiTokenSecret (ConvertTo-SecureString 's' -AsPlainText -Force)

            { Invoke-ProxmoxApiRequest -Connection $token -Method Get -Path '/version' } | Should -Throw '*596*'
            Should -Invoke Invoke-RestMethod -Times 3 -Exactly
        }
    }

    It 'does not retry a 401 more than once, or for API tokens' {
        InModuleScope PSProxmox {
            Mock Invoke-ProxmoxLogin {}
            Mock Invoke-RestMethod {
                $response = [System.Net.Http.HttpResponseMessage]::new([System.Net.HttpStatusCode]::Unauthorized)
                throw [Microsoft.PowerShell.Commands.HttpResponseException]::new('401 No ticket', $response)
            }
            $ticket = New-ProxmoxConnection -Server 'pve.test' -Credential ([pscredential]::new('root@pam', (ConvertTo-SecureString 'pw' -AsPlainText -Force)))
            $ticket.CsrfPreventionToken = 'csrf'
            $ticket.TicketIssuedAt = [datetime]::UtcNow
            $token = New-ProxmoxConnection -Server 'pve.test' -ApiTokenId 'root@pam!t' -ApiTokenSecret (ConvertTo-SecureString 's' -AsPlainText -Force)

            { Invoke-ProxmoxApiRequest -Connection $ticket -Method Get -Path '/version' } | Should -Throw '*401*'
            { Invoke-ProxmoxApiRequest -Connection $token -Method Get -Path '/version' } | Should -Throw '*401*'
            Should -Invoke Invoke-RestMethod -Times 3 -Exactly
            Should -Invoke Invoke-ProxmoxLogin -Times 1 -Exactly
        }
    }

    It 'stores the ticket cookie and CSRF token on the connection' {
        InModuleScope PSProxmox {
            Mock Invoke-ProxmoxApiRequest {
                [pscustomobject]@{ ticket = 'PVE:root@pam:TICKET'; CSRFPreventionToken = 'csrf-value' }
            } -ParameterFilter { $Path -eq '/access/ticket' -and $SkipLogin }

            $connection = New-ProxmoxConnection -Server 'pve.test' -Credential ([pscredential]::new('root@pam', (ConvertTo-SecureString 'pw' -AsPlainText -Force)))
            Invoke-ProxmoxLogin -Connection $connection

            $connection.CsrfPreventionToken | Should -Be 'csrf-value'
            $connection.TicketIssuedAt | Should -BeGreaterThan ([datetime]::UtcNow.AddMinutes(-1))
            $connection.Session.Cookies.GetCookies([uri]$connection.BaseUri)['PVEAuthCookie'].Value | Should -Be 'PVE:root@pam:TICKET'
        }
    }

    It 'throws when Proxmox returns no ticket' {
        InModuleScope PSProxmox {
            Mock Invoke-ProxmoxApiRequest { [pscustomobject]@{} }
            $connection = New-ProxmoxConnection -Server 'pve.test' -Credential ([pscredential]::new('root@pam', (ConvertTo-SecureString 'pw' -AsPlainText -Force)))

            { Invoke-ProxmoxLogin -Connection $connection } | Should -Throw '*did not return an authentication ticket*'
        }
    }
}
