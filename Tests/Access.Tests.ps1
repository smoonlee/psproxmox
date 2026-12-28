BeforeAll {
    Import-Module "$PSScriptRoot/../PSProxmox.psd1" -Force

    $script:connection = [pscustomobject]@{
        PSTypeName = 'PSProxmox.Connection'
        Id = 'test'
        Server = '172.18.131.146'
        Port = 8006
        DefaultNode = 'pve'
        SkipCertificateCheck = $true
    }
}

Describe 'Users' {
    It 'lists users with groups, tokens, and expiry' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @(
                [pscustomobject]@{ userid = 'root@pam'; enable = 1; expire = 0; tokens = @([pscustomobject]@{ tokenid = 'github-copilot' }) }
                [pscustomobject]@{ userid = 'automation@pve'; enable = 0; expire = 1798761600; email = 'ops@lab.test'; groups = 'admins,ops' }
            )
        } -ParameterFilter { $Path -eq '/access/users' -and $Query.full -eq 1 }

        $users = @(Get-ProxmoxUser -Connection $connection)

        $users.UserId | Should -Be @('automation@pve', 'root@pam')
        $users[0].Realm | Should -Be 'pve'
        $users[0].Enabled | Should -BeFalse
        $users[0].Expires | Should -Be ([DateTimeOffset]::FromUnixTimeSeconds(1798761600).LocalDateTime)
        $users[0].Groups | Should -Be @('admins', 'ops')
        $users[1].Expires | Should -BeNullOrEmpty
        $users[1].Tokens | Should -Be @('root@pam!github-copilot')
        (Get-ProxmoxUser '*@pam' -Connection $connection).UserId | Should -Be 'root@pam'
    }

    It 'creates a user' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}
        $password = ConvertTo-SecureString 'P@ssw0rd!' -AsPlainText -Force

        New-ProxmoxUser automation@pve -Password $password -Email ops@lab.test -Group admins, ops -Expires ([DateTimeOffset]::FromUnixTimeSeconds(1798761600).LocalDateTime) -Comment 'CI' -Connection $connection

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Post' -and $Path -eq '/access/users' -and $Body.userid -eq 'automation@pve' -and $Body.password -eq 'P@ssw0rd!' -and
            $Body.email -eq 'ops@lab.test' -and $Body.groups -eq 'admins,ops' -and $Body.expire -eq 1798761600 -and $Body.enable -eq $true -and $Body.comment -eq 'CI'
        }
    }

    It 'rejects a user ID without a realm' {
        { New-ProxmoxUser automation -Connection $connection } | Should -Throw
    }

    It 'removes a user' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}

        Remove-ProxmoxUser automation@pve -Connection $connection -Confirm:$false

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Method -eq 'Delete' -and $Path -eq '/access/users/automation%40pve' }
    }
}

Describe 'API tokens' {
    It 'lists the tokens of a user' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @([pscustomobject]@{ tokenid = 'ci'; privsep = 1; expire = 0; comment = 'Pipeline' }, [pscustomobject]@{ tokenid = 'full'; privsep = 0 })
        } -ParameterFilter { $Path -eq '/access/users/root%40pam/token' }

        $tokens = @(Get-ProxmoxApiToken root@pam -Connection $connection)

        $tokens.TokenId | Should -Be @('root@pam!ci', 'root@pam!full')
        $tokens[0].PrivilegeSeparation | Should -BeTrue
        $tokens[1].PrivilegeSeparation | Should -BeFalse
        $tokens[0].Comment | Should -Be 'Pipeline'
    }

    It 'lists the tokens of every user when no user is given' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @([pscustomobject]@{ userid = 'root@pam'; tokens = @([pscustomobject]@{ tokenid = 'a' }) }, [pscustomobject]@{ userid = 'ci@pve'; tokens = @([pscustomobject]@{ tokenid = 'b' }) })
        } -ParameterFilter { $Path -eq '/access/users' }

        (Get-ProxmoxApiToken -Connection $connection).TokenId | Should -Be @('ci@pve!b', 'root@pam!a')
    }

    It 'creates a token, returns the secret as a SecureString, and can save it with the connection settings' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            [pscustomobject]@{ 'full-tokenid' = 'ci@pve!deploy'; value = '11111111-2222-3333-4444-555555555555' }
        }
        Mock Save-ProxmoxCredential -ModuleName PSProxmox {}

        $token = New-ProxmoxApiToken ci@pve deploy -Comment 'Deploy' -PrivilegeSeparation $false -SaveAs lab-deploy -Connection $connection

        $token.TokenId | Should -Be 'ci@pve!deploy'
        $token.Secret | Should -BeOfType [securestring]
        $token.SavedAs | Should -Be 'lab-deploy'
        ($token | Out-String) | Should -Not -Match '11111111'
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Post' -and $Path -eq '/access/users/ci%40pve/token/deploy' -and $Body.privsep -eq $false -and $Body.comment -eq 'Deploy'
        }
        Should -Invoke Save-ProxmoxCredential -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Name -eq 'lab-deploy' -and $ApiTokenId -eq 'ci@pve!deploy' -and $Server -eq '172.18.131.146' -and $Port -eq 8006 -and $DefaultNode -eq 'pve' -and $SkipCertificateCheck
        }
    }

    It 'removes tokens piped from Get-ProxmoxApiToken' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}

        [pscustomobject]@{ UserId = 'ci@pve'; Name = 'deploy' } | Remove-ProxmoxApiToken -Connection $connection -Confirm:$false

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Method -eq 'Delete' -and $Path -eq '/access/users/ci%40pve/token/deploy' }
    }
}

Describe 'Roles and permissions' {
    It 'lists roles with their privileges' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @([pscustomobject]@{ roleid = 'PVEAuditor'; special = 1; privs = 'VM.Audit,Sys.Audit' }, [pscustomobject]@{ roleid = 'Custom'; privs = 'VM.PowerMgmt' })
        }

        $roles = @(Get-ProxmoxRole -Connection $connection)

        $roles.Name | Should -Be @('Custom', 'PVEAuditor')
        $roles[1].BuiltIn | Should -BeTrue
        $roles[1].Privileges | Should -Be @('Sys.Audit', 'VM.Audit')
        (Get-ProxmoxRole PVE* -Connection $connection).Name | Should -Be 'PVEAuditor'
    }

    It 'lists permissions, filtered by path and principal' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @(
                [pscustomobject]@{ path = '/'; type = 'token'; ugid = 'root@pam!github-copilot'; roleid = 'PVEAuditor'; propagate = 1 }
                [pscustomobject]@{ path = '/vms/100'; type = 'user'; ugid = 'ci@pve'; roleid = 'PVEVMUser'; propagate = 0 }
            )
        }

        $all = @(Get-ProxmoxPermission -Connection $connection)
        $all[0].PrincipalType | Should -Be 'Token'
        $all[1].Propagate | Should -BeFalse
        (Get-ProxmoxPermission -Path /vms/100 -Connection $connection).Principal | Should -Be 'ci@pve'
        (Get-ProxmoxPermission -Principal '*!*' -Connection $connection).Role | Should -Be 'PVEAuditor'
    }

    It 'grants roles to users, tokens, and groups, detected from their names' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}

        Grant-ProxmoxPermission -Principal 'root@pam!ci', 'ci@pve', 'admins' -Role PVEVMAdmin, PVEDatastoreUser -Path /vms -Connection $connection

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Put' -and $Path -eq '/access/acl' -and $Body.path -eq '/vms' -and $Body.roles -eq 'PVEVMAdmin,PVEDatastoreUser' -and
            $Body.tokens -eq 'root@pam!ci' -and $Body.users -eq 'ci@pve' -and $Body.groups -eq 'admins' -and $Body.propagate -eq $true -and -not $Body.ContainsKey('delete')
        }
    }

    It 'grants to a token piped from New-ProxmoxApiToken' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}

        [pscustomobject]@{ TokenId = 'ci@pve!deploy' } | Grant-ProxmoxPermission -Role PVEAuditor -NoPropagate -Connection $connection

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Body.tokens -eq 'ci@pve!deploy' -and $Body.path -eq '/' -and $Body.propagate -eq $false }
    }

    It 'revokes permissions piped from Get-ProxmoxPermission' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}

        [pscustomobject]@{ Path = '/vms/100'; Principal = 'ci@pve'; Role = 'PVEVMUser' } | Revoke-ProxmoxPermission -Connection $connection

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Body.path -eq '/vms/100' -and $Body.users -eq 'ci@pve' -and $Body.roles -eq 'PVEVMUser' -and $Body.delete -eq $true
        }
    }

    It 'rejects principal names it cannot classify' {
        { Grant-ProxmoxPermission -Principal 'a@b@c' -Role PVEAuditor -Connection $connection } | Should -Throw "*isn't a user*"
    }
}

Describe 'Changing users and groups' {
    BeforeEach {
        $script:requests = [System.Collections.Generic.List[object]]::new()
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            $script:requests.Add([pscustomobject]@{ Method = $Method; Path = $Path; Body = $Body })
            if ($Method -eq 'Get' -and $Path -like '/access/users/*') { [pscustomobject]@{ groups = @('admins', 'ops') } }
        }
    }

    It 'changes only the given user settings and clears empty ones' {
        Set-ProxmoxUser automation@pve -Enabled $false -Email '' -Comment 'Disabled' -NeverExpires -Connection $connection

        $requests.Count | Should -Be 1
        $requests[0].Method | Should -Be 'Put'
        $requests[0].Path | Should -Be '/access/users/automation%40pve'
        $requests[0].Body.enable | Should -BeFalse
        $requests[0].Body.comment | Should -Be 'Disabled'
        $requests[0].Body.expire | Should -Be 0
        $requests[0].Body.delete | Should -Be 'email'
    }

    It 'changes a password through the password endpoint' {
        $password = ConvertTo-SecureString 'N3w-Passw0rd!' -AsPlainText -Force

        Set-ProxmoxUser automation@pve -Password $password -Connection $connection

        $requests.Count | Should -Be 1
        $requests[0].Path | Should -Be '/access/password'
        $requests[0].Body.userid | Should -Be 'automation@pve'
        $requests[0].Body.password | Should -Be 'N3w-Passw0rd!'
    }

    It 'rejects -Expires with -NeverExpires' {
        { Set-ProxmoxUser automation@pve -Expires (Get-Date) -NeverExpires -Connection $connection } | Should -Throw '*cannot be used together*'
    }

    It 'lists groups with their members' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @([pscustomobject]@{ groupid = 'ops'; users = 'b@pve,a@pve'; comment = 'Operations' }, [pscustomobject]@{ groupid = 'admins' })
        }

        $groups = @(Get-ProxmoxGroup -Connection $connection)

        $groups.Name | Should -Be @('admins', 'ops')
        $groups[1].Members | Should -Be @('a@pve', 'b@pve')
        $groups[0].Members.Count | Should -Be 0
    }

    It 'creates and removes groups' {
        New-ProxmoxGroup ops -Comment 'Operations' -Connection $connection
        Remove-ProxmoxGroup ops -Connection $connection -Confirm:$false

        $requests[0].Method | Should -Be 'Post'
        $requests[0].Body.groupid | Should -Be 'ops'
        $requests[1].Method | Should -Be 'Delete'
        $requests[1].Path | Should -Be '/access/groups/ops'
    }

    It 'adds members by appending the group' {
        @([pscustomobject]@{ UserId = 'a@pve' }, [pscustomobject]@{ UserId = 'b@pve' }) | Add-ProxmoxGroupMember -Group ops -Connection $connection

        $requests.Path | Should -Be @('/access/users/a%40pve', '/access/users/b%40pve')
        $requests[0].Body.groups | Should -Be 'ops'
        $requests[0].Body.append | Should -BeTrue
    }

    It 'removes a member by rewriting the user''s other groups' {
        Remove-ProxmoxGroupMember -Group ops -UserId a@pve -Connection $connection

        $requests[1].Method | Should -Be 'Put'
        $requests[1].Body.groups | Should -Be 'admins'
    }

    It 'leaves users that are not in the group unchanged' {
        Remove-ProxmoxGroupMember -Group devs -UserId a@pve -Connection $connection

        @($requests | Where-Object Method -EQ 'Put').Count | Should -Be 0
    }
}