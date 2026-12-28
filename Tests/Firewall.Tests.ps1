BeforeAll {
    Import-Module "$PSScriptRoot/../PSProxmox.psd1" -Force

    $script:connection = [pscustomobject]@{ PSTypeName = 'PSProxmox.Connection'; Id = 'test'; DefaultNode = 'pve01' }
}

Describe 'Resolve-ProxmoxFirewallPath' {
    It 'maps <Case> to <Expected>' -TestCases @(
        @{ Case = 'no scope'; Arguments = @{}; Expected = '/cluster/firewall/rules' }
        @{ Case = 'a VM ID'; Arguments = @{ VMId = 101 }; Expected = '/nodes/pve01/qemu/101/firewall/rules' }
        @{ Case = 'a container'; Arguments = @{ Scope = 'Container'; VMId = 200; Node = 'pve02' }; Expected = '/nodes/pve02/lxc/200/firewall/rules' }
        @{ Case = 'a node'; Arguments = @{ Scope = 'Node' }; Expected = '/nodes/pve01/firewall/rules' }
        @{ Case = 'a security group'; Arguments = @{ Group = 'web' }; Expected = '/cluster/firewall/groups/web' }
        @{ Case = 'a cluster-scope group'; Arguments = @{ Scope = 'Cluster'; Group = 'web' }; Expected = '/cluster/firewall/groups/web' }
    ) {
        InModuleScope PSProxmox -Parameters @{ Arguments = $Arguments; Expected = $Expected; Conn = $connection } {
            (Resolve-ProxmoxFirewallPath @Arguments -Connection $Conn).RulesPath | Should -Be $Expected
        }
    }

    It 'rejects <Case>' -TestCases @(
        @{ Case = 'a VM scope without VM ID'; Arguments = @{ Scope = 'VM' }; Message = '*-VMId is required*' }
        @{ Case = 'a VM ID at node scope'; Arguments = @{ Scope = 'Node'; VMId = 101 }; Message = '*-VMId cannot be used*' }
        @{ Case = 'a group with a VM ID'; Arguments = @{ Group = 'web'; VMId = 101 }; Message = '*-Group cannot be combined with -VMId*' }
        @{ Case = 'a group at node scope'; Arguments = @{ Group = 'web'; Scope = 'Node' }; Message = '*-Group cannot be combined with -Scope Node*' }
        @{ Case = 'a disallowed scope'; Arguments = @{ Scope = 'Node'; AllowedScope = @('Cluster', 'VM') }; Message = "*doesn't support the Node scope*" }
    ) {
        InModuleScope PSProxmox -Parameters @{ Arguments = $Arguments; Message = $Message; Conn = $connection } {
            { Resolve-ProxmoxFirewallPath @Arguments -Connection $Conn } | Should -Throw $Message
        }
    }
}

Describe 'Get-ProxmoxFirewallRule' {
    BeforeEach {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @(
                [pscustomobject]@{ pos = 1; type = 'group'; action = 'webservers'; enable = 1; iface = 'net0' }
                [pscustomobject]@{ pos = 0; type = 'in'; action = 'ACCEPT'; enable = 1; macro = 'SSH'; source = '10.0.0.0/24'; log = 'info'; comment = 'admin' }
                [pscustomobject]@{ pos = 2; type = 'out'; action = 'DROP'; proto = 'tcp'; dest = '+blocked'; sport = '1024:65535'; dport = '25'; 'icmp-type' = $null }
            )
        }
    }

    It 'returns cluster rules sorted by position with friendly properties' {
        $rules = @(Get-ProxmoxFirewallRule -Connection $connection)

        $rules.Position | Should -Be @(0, 1, 2)
        $rules[0].PSObject.TypeNames | Should -Contain 'PSProxmox.FirewallRule'
        $rules[0].Direction | Should -Be 'In'
        $rules[0].Action | Should -Be 'ACCEPT'
        $rules[0].Macro | Should -Be 'SSH'
        $rules[0].Source | Should -Be '10.0.0.0/24'
        $rules[0].Log | Should -Be 'info'
        $rules[0].Comment | Should -Be 'admin'
        $rules[0].Enabled | Should -BeTrue
        $rules[1].Direction | Should -Be 'Group'
        $rules[1].Action | Should -Be 'webservers'
        $rules[1].Interface | Should -Be 'net0'
        $rules[2].Enabled | Should -BeFalse
        $rules[2].Protocol | Should -Be 'tcp'
        $rules[2].Destination | Should -Be '+blocked'
        $rules[2].SourcePort | Should -Be '1024:65535'
        $rules[2].DestinationPort | Should -Be '25'
        $rules[0].Scope | Should -Be 'Cluster'
        $rules[0].VMId | Should -BeNullOrEmpty
        $rules[0].Node | Should -BeNullOrEmpty
        $rules[0].Connection | Should -Be 'test'
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Method -eq 'Get' -and $Path -eq '/cluster/firewall/rules' }
    }

    It 'reads VM rules for VMs piped in' {
        $rules = @([pscustomobject]@{ VMId = 101; Node = 'pve02'; Name = 'web01' } | Get-ProxmoxFirewallRule -Connection $connection)

        $rules[0].Scope | Should -Be 'VM'
        $rules[0].VMId | Should -Be 101
        $rules[0].Node | Should -Be 'pve02'
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Path -eq '/nodes/pve02/qemu/101/firewall/rules' }
    }

    It 'reads container, node, and security group rules' {
        Get-ProxmoxFirewallRule -Scope Container -VMId 200 -Connection $connection | Out-Null
        Get-ProxmoxFirewallRule -Scope Node -Connection $connection | Out-Null
        $groupRules = @(Get-ProxmoxFirewallRule -Group webservers -Connection $connection)

        $groupRules[0].Group | Should -Be 'webservers'
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Path -eq '/nodes/pve01/lxc/200/firewall/rules' }
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Path -eq '/nodes/pve01/firewall/rules' }
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Path -eq '/cluster/firewall/groups/webservers' }
    }
}

Describe 'New-ProxmoxFirewallRule' {
    BeforeEach {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}
    }

    It 'creates an enabled rule with mapped Proxmox values' {
        New-ProxmoxFirewallRule -VMId 101 -Direction In -Action Accept -Protocol tcp -Source 10.0.0.0/24 -Destination 10.0.0.5 `
            -SourcePort 1024:65535 -DestinationPort 443 -Interface net0 -Comment 'HTTPS' -Log info -Connection $connection

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Post' -and $Path -eq '/nodes/pve01/qemu/101/firewall/rules' -and
            $Body.type -ceq 'in' -and $Body.action -ceq 'ACCEPT' -and $Body.enable -eq $true -and $Body.proto -eq 'tcp' -and
            $Body.source -eq '10.0.0.0/24' -and $Body.dest -eq '10.0.0.5' -and $Body.sport -eq '1024:65535' -and $Body.dport -eq '443' -and
            $Body.iface -eq 'net0' -and $Body.comment -eq 'HTTPS' -and $Body.log -eq 'info' -and -not $Body.ContainsKey('macro')
        }
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 0 -Exactly -ParameterFilter { $Method -eq 'Put' }
    }

    It 'creates a disabled outbound macro rule at cluster level' {
        New-ProxmoxFirewallRule -Direction Out -Action Reject -Macro DNS -Disabled -Connection $connection

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Path -eq '/cluster/firewall/rules' -and $Body.type -ceq 'out' -and $Body.action -ceq 'REJECT' -and $Body.macro -eq 'DNS' -and $Body.enable -eq $false
        }
    }

    It 'inserts a security group rule' {
        New-ProxmoxFirewallRule -Scope Container -VMId 200 -SecurityGroup webservers -Interface net0 -Connection $connection

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Path -eq '/nodes/pve01/lxc/200/firewall/rules' -and $Body.type -eq 'group' -and $Body.action -ceq 'webservers' -and $Body.iface -eq 'net0' -and $Body.enable -eq $true
        }
    }

    It 'adds a rule to a security group' {
        New-ProxmoxFirewallRule -Group webservers -Direction In -Action Accept -Macro HTTP -Connection $connection

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Method -eq 'Post' -and $Path -eq '/cluster/firewall/groups/webservers' }
    }

    It 'moves the new rule to -Position' {
        New-ProxmoxFirewallRule -Direction In -Action Drop -Position 3 -Connection $connection

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Put' -and $Path -eq '/cluster/firewall/rules/0' -and $Body.moveto -eq 4 -and $Body.Count -eq 1
        }
    }

    It 'returns the created rule with -PassThru' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @(
                [pscustomobject]@{ pos = 0; type = 'in'; action = 'ACCEPT'; enable = 1 }
                [pscustomobject]@{ pos = 1; type = 'in'; action = 'DROP'; enable = 1 }
            )
        } -ParameterFilter { $Method -eq 'Get' }

        $rule = New-ProxmoxFirewallRule -Direction In -Action Drop -Position 5 -PassThru -Connection $connection

        $rule.Position | Should -Be 1
        $rule.Action | Should -Be 'DROP'
    }

    It 'requires a direction unless a security group is given' {
        { New-ProxmoxFirewallRule -Action Accept -Connection $connection } | Should -Throw
    }

    It 'does nothing with -WhatIf' {
        New-ProxmoxFirewallRule -Direction In -Action Accept -Connection $connection -WhatIf

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 0 -Exactly
    }
}

Describe 'Set-ProxmoxFirewallRule' {
    BeforeEach {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}
    }

    It 'changes only bound settings and clears empty ones' {
        Set-ProxmoxFirewallRule -Position 2 -VMId 101 -Enabled $false -Action Reject -Source 10.0.0.1 -Comment '' -DestinationPort '' -Connection $connection

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Put' -and $Path -eq '/nodes/pve01/qemu/101/firewall/rules/2' -and
            $Body.enable -eq $false -and $Body.action -ceq 'REJECT' -and $Body.source -eq '10.0.0.1' -and $Body.delete -eq 'dport,comment' -and
            -not $Body.ContainsKey('dest') -and -not $Body.ContainsKey('moveto') -and $Body.Count -eq 4
        }
    }

    It 'moves a rule in a separate request, adjusting for downward moves' {
        Set-ProxmoxFirewallRule -Position 1 -Comment 'x' -MoveTo 3 -Connection $connection
        Set-ProxmoxFirewallRule -Position 4 -MoveTo 0 -Connection $connection

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Path -eq '/cluster/firewall/rules/1' -and $Body.comment -eq 'x' -and -not $Body.ContainsKey('moveto') }
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Path -eq '/cluster/firewall/rules/1' -and $Body.moveto -eq 4 -and $Body.Count -eq 1 }
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Path -eq '/cluster/firewall/rules/4' -and $Body.moveto -eq 0 }
    }

    It 'takes rules from the pipeline' {
        $rule = [pscustomobject]@{ PSTypeName = 'PSProxmox.FirewallRule'; Position = 3; Scope = 'Container'; VMId = 200; Node = 'pve02'; Group = $null; Connection = 'unknown'; Comment = 'old' }
        $rule | Set-ProxmoxFirewallRule -Macro SSH -Connection $connection

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Path -eq '/nodes/pve02/lxc/200/firewall/rules/3' -and $Body.macro -eq 'SSH' -and $Body.Count -eq 1
        }
    }

    It 'takes cluster and group rules from the pipeline' {
        [pscustomobject]@{ Position = 0; Scope = 'Cluster'; VMId = $null; Node = $null; Group = 'web' } | Set-ProxmoxFirewallRule -Enabled $true -Connection $connection

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Path -eq '/cluster/firewall/groups/web/0' -and $Body.enable -eq $true }
    }

    It 'sends nothing when no setting is given' {
        Set-ProxmoxFirewallRule -Position 0 -MoveTo 0 -Connection $connection

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 0 -Exactly
    }

    It 'returns the moved rule with -PassThru' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            0..3 | ForEach-Object { [pscustomobject]@{ pos = $_; type = 'in'; action = 'ACCEPT'; comment = "rule$_" } }
        } -ParameterFilter { $Method -eq 'Get' }

        (Set-ProxmoxFirewallRule -Position 0 -MoveTo 2 -PassThru -Connection $connection).Comment | Should -Be 'rule2'
    }
}

Describe 'Remove-ProxmoxFirewallRule' {
    BeforeEach {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}
    }

    It 'deletes piped rules from the highest position down' {
        $script:deleted = [System.Collections.Generic.List[string]]::new()
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { $script:deleted.Add($Path) } -ParameterFilter { $Method -eq 'Delete' }

        @(
            [pscustomobject]@{ Position = 1; Scope = 'VM'; VMId = 101; Node = 'pve01' }
            [pscustomobject]@{ Position = 4; Scope = 'VM'; VMId = 101; Node = 'pve01' }
            [pscustomobject]@{ Position = 2; Scope = 'VM'; VMId = 101; Node = 'pve01' }
            [pscustomobject]@{ Position = 2; Scope = 'VM'; VMId = 101; Node = 'pve01' }
        ) | Remove-ProxmoxFirewallRule -Connection $connection -Confirm:$false

        $script:deleted | Should -Be @(
            '/nodes/pve01/qemu/101/firewall/rules/4'
            '/nodes/pve01/qemu/101/firewall/rules/2'
            '/nodes/pve01/qemu/101/firewall/rules/1'
        )
    }

    It 'deletes a single cluster rule and honours -WhatIf' {
        Remove-ProxmoxFirewallRule -Position 0 -Connection $connection -WhatIf
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 0 -Exactly

        Remove-ProxmoxFirewallRule -Position 0 -Connection $connection -Confirm:$false
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Method -eq 'Delete' -and $Path -eq '/cluster/firewall/rules/0' }
    }
}

Describe 'Firewall options' {
    It 'reads VM options with defaults for unset values' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            [pscustomobject]@{ enable = 1; policy_in = 'ACCEPT'; dhcp = 1; macfilter = 0; log_level_in = 'info' }
        } -ParameterFilter { $Path -eq '/nodes/pve01/qemu/101/firewall/options' }

        $options = Get-ProxmoxFirewallOption -VMId 101 -Connection $connection

        $options.PSObject.TypeNames | Should -Contain 'PSProxmox.FirewallOption'
        $options.Scope | Should -Be 'VM'
        $options.VMId | Should -Be 101
        $options.Enabled | Should -BeTrue
        $options.PolicyIn | Should -Be 'ACCEPT'
        $options.PolicyOut | Should -Be 'ACCEPT'
        $options.LogLevelIn | Should -Be 'info'
        $options.LogLevelOut | Should -Be 'nolog'
        $options.Dhcp | Should -BeTrue
        $options.MacFilter | Should -BeFalse
        $options.Ndp | Should -BeTrue
        $options.IPFilter | Should -BeFalse
        $options.Options.dhcp | Should -Be 1
    }

    It 'reads cluster and node options' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { [pscustomobject]@{ ebtables = 0 } } -ParameterFilter { $Path -eq '/cluster/firewall/options' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { [pscustomobject]@{ nosmurfs = 0; nf_conntrack_max = 131072 } } -ParameterFilter { $Path -eq '/nodes/pve02/firewall/options' }

        $cluster = Get-ProxmoxFirewallOption -Connection $connection
        $cluster.Enabled | Should -BeFalse
        $cluster.PolicyIn | Should -Be 'DROP'
        $cluster.Ebtables | Should -BeFalse
        $cluster.PSObject.Properties.Name | Should -Not -Contain 'Dhcp'

        $node = Get-ProxmoxFirewallOption -Scope Node -Node pve02 -Connection $connection
        $node.Enabled | Should -BeTrue
        $node.SmurfFilter | Should -BeFalse
        $node.ConntrackMax | Should -Be 131072
        $node.PSObject.Properties.Name | Should -Not -Contain 'PolicyIn'
    }

    It 'changes only bound options' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}

        Set-ProxmoxFirewallOption -Scope Container -VMId 200 -Enabled $true -PolicyIn Drop -Dhcp $true -IPFilter $false -LogLevelIn warning -Option @{ radv = 1 } -Connection $connection

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Put' -and $Path -eq '/nodes/pve01/lxc/200/firewall/options' -and $Body.enable -eq $true -and $Body.policy_in -ceq 'DROP' -and
            $Body.dhcp -eq $true -and $Body.ipfilter -eq $false -and $Body.log_level_in -eq 'warning' -and $Body.radv -eq 1 -and $Body.Count -eq 6
        }
    }

    It 'enables the cluster firewall and returns options with -PassThru' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {} -ParameterFilter { $Method -eq 'Put' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { [pscustomobject]@{ enable = 1 } } -ParameterFilter { $Method -eq 'Get' }

        $result = Set-ProxmoxFirewallOption -Enabled $true -Ebtables $true -PassThru -Connection $connection

        $result.Enabled | Should -BeTrue
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Method -eq 'Put' -and $Path -eq '/cluster/firewall/options' -and $Body.ebtables -eq $true }
    }

    It 'rejects settings that do not apply to the scope' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}

        { Set-ProxmoxFirewallOption -Dhcp $true -Connection $connection } | Should -Throw "*-Dhcp doesn't apply to the Cluster firewall*"
        { Set-ProxmoxFirewallOption -Scope Node -PolicyIn Drop -Connection $connection } | Should -Throw '*-PolicyIn*'
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 0 -Exactly
    }
}

Describe 'Firewall IP sets' {
    BeforeEach {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @(
                [pscustomobject]@{ name = 'trusted'; comment = 'Admin networks' }
                [pscustomobject]@{ name = 'blocked' }
            )
        } -ParameterFilter { $Method -eq 'Get' -and $Path -like '*/ipset' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @(
                [pscustomobject]@{ cidr = '10.0.0.0/24'; comment = 'LAN' }
                [pscustomobject]@{ cidr = '10.0.0.66'; nomatch = 1 }
            )
        } -ParameterFilter { $Method -eq 'Get' -and $Path -like '*/ipset/trusted' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { @() } -ParameterFilter { $Method -eq 'Get' -and $Path -like '*/ipset/blocked' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {} -ParameterFilter { $Method -ne 'Get' }
    }

    It 'lists IP sets with their entries' {
        $sets = @(Get-ProxmoxFirewallIPSet -Connection $connection)

        $sets.Name | Should -Be @('blocked', 'trusted')
        $trusted = $sets[1]
        $trusted.PSObject.TypeNames | Should -Contain 'PSProxmox.FirewallIPSet'
        $trusted.Comment | Should -Be 'Admin networks'
        $trusted.EntryCount | Should -Be 2
        $trusted.Entries[0].CIDR | Should -Be '10.0.0.0/24'
        $trusted.Entries[0].Comment | Should -Be 'LAN'
        $trusted.Entries[0].NoMatch | Should -BeFalse
        $trusted.Entries[1].NoMatch | Should -BeTrue
        $trusted.Entries[1].IPSetName | Should -Be 'trusted'
        $trusted.Entries[1].Scope | Should -Be 'Cluster'
        $sets[0].EntryCount | Should -Be 0
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Path -eq '/cluster/firewall/ipset' }
    }

    It 'filters by name and only reads matching entries' {
        $set = Get-ProxmoxFirewallIPSet tru* -VMId 101 -Connection $connection

        $set.Name | Should -Be 'trusted'
        $set.VMId | Should -Be 101
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Path -eq '/nodes/pve01/qemu/101/firewall/ipset' }
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 0 -Exactly -ParameterFilter { $Path -like '*/ipset/blocked' }
    }

    It 'reports an exact name that is not found' {
        Get-ProxmoxFirewallIPSet -Name missing -Connection $connection -ErrorVariable setErrors -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        $setErrors[0].Exception.Message | Should -Be "No IP set named 'missing' was found."
    }

    It 'does not support the node scope' {
        { Get-ProxmoxFirewallIPSet -Scope Node -Connection $connection } | Should -Throw
    }

    It 'creates an IP set and returns it with -PassThru' {
        $set = New-ProxmoxFirewallIPSet -Name trusted -Comment 'Admin networks' -PassThru -Connection $connection

        $set.Name | Should -Be 'trusted'
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Post' -and $Path -eq '/cluster/firewall/ipset' -and $Body.name -eq 'trusted' -and $Body.comment -eq 'Admin networks'
        }
    }

    It 'rejects invalid IP set names' {
        { New-ProxmoxFirewallIPSet -Name '1bad' -Connection $connection } | Should -Throw
    }

    It 'deletes an IP set, with force only when asked' {
        Remove-ProxmoxFirewallIPSet -Name trusted -Scope Container -VMId 200 -Connection $connection -Confirm:$false
        Remove-ProxmoxFirewallIPSet -Name blocked -Force -Connection $connection -Confirm:$false

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Delete' -and $Path -eq '/nodes/pve01/lxc/200/firewall/ipset/trusted' -and -not $Query.ContainsKey('force')
        }
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Delete' -and $Path -eq '/cluster/firewall/ipset/blocked' -and $Query.force -eq 1
        }
    }

    It 'adds several entries' {
        Add-ProxmoxFirewallIPSetEntry -Name trusted -CIDR 10.0.0.0/24, 192.168.1.5 -Comment 'Office' -NoMatch -VMId 101 -Connection $connection

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 2 -Exactly -ParameterFilter {
            $Method -eq 'Post' -and $Path -eq '/nodes/pve01/qemu/101/firewall/ipset/trusted' -and $Body.comment -eq 'Office' -and $Body.nomatch -eq $true
        }
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Body.cidr -eq '192.168.1.5' }
    }

    It 'adds an entry without optional settings' {
        Add-ProxmoxFirewallIPSetEntry trusted 10.1.0.0/16 -Connection $connection

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Post' -and $Path -eq '/cluster/firewall/ipset/trusted' -and $Body.cidr -eq '10.1.0.0/16' -and $Body.Count -eq 1
        }
    }

    It 'removes entries piped from Get-ProxmoxFirewallIPSet with the CIDR escaped' {
        (Get-ProxmoxFirewallIPSet trusted -Connection $connection).Entries | Remove-ProxmoxFirewallIPSetEntry -Connection $connection -Confirm:$false

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Method -eq 'Delete' -and $Path -eq '/cluster/firewall/ipset/trusted/10.0.0.0%2F24' }
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Method -eq 'Delete' -and $Path -eq '/cluster/firewall/ipset/trusted/10.0.0.66' }
    }
}

Describe 'Firewall security groups' {
    BeforeEach {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @(
                [pscustomobject]@{ group = 'webservers'; comment = 'HTTP and HTTPS' }
                [pscustomobject]@{ group = 'dbservers' }
            )
        } -ParameterFilter { $Method -eq 'Get' -and $Path -eq '/cluster/firewall/groups' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @(
                [pscustomobject]@{ pos = 0; type = 'in'; action = 'ACCEPT'; macro = 'HTTP'; enable = 1 }
                [pscustomobject]@{ pos = 1; type = 'in'; action = 'ACCEPT'; macro = 'HTTPS'; enable = 1 }
            )
        } -ParameterFilter { $Method -eq 'Get' -and $Path -eq '/cluster/firewall/groups/webservers' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { @() } -ParameterFilter { $Method -eq 'Get' -and $Path -eq '/cluster/firewall/groups/dbservers' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {} -ParameterFilter { $Method -ne 'Get' }
    }

    It 'lists groups with their rules' {
        $groups = @(Get-ProxmoxFirewallGroup -Connection $connection)

        $groups.Name | Should -Be @('dbservers', 'webservers')
        $web = $groups[1]
        $web.PSObject.TypeNames | Should -Contain 'PSProxmox.FirewallGroup'
        $web.Comment | Should -Be 'HTTP and HTTPS'
        $web.RuleCount | Should -Be 2
        $web.Rules[1].Macro | Should -Be 'HTTPS'
        $web.Rules[1].Group | Should -Be 'webservers'
        $groups[0].RuleCount | Should -Be 0
    }

    It 'filters groups by name' {
        (Get-ProxmoxFirewallGroup web* -Connection $connection).Name | Should -Be 'webservers'
        Get-ProxmoxFirewallGroup -Name nope -Connection $connection -ErrorVariable groupErrors -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        $groupErrors[0].Exception.Message | Should -Be "No security group named 'nope' was found."
    }

    It 'creates a group' {
        $group = New-ProxmoxFirewallGroup -Name webservers -Comment 'HTTP and HTTPS' -PassThru -Connection $connection

        $group.Name | Should -Be 'webservers'
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Post' -and $Path -eq '/cluster/firewall/groups' -and $Body.group -eq 'webservers' -and $Body.comment -eq 'HTTP and HTTPS'
        }
    }

    It 'rejects group names longer than 18 characters' {
        { New-ProxmoxFirewallGroup -Name 'a-very-long-group-name' -Connection $connection } | Should -Throw
    }

    It 'deletes an empty group' {
        Remove-ProxmoxFirewallGroup -Name dbservers -Connection $connection -Confirm:$false

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Method -eq 'Delete' }
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Method -eq 'Delete' -and $Path -eq '/cluster/firewall/groups/dbservers' }
    }

    It 'removes the rules first with -Force' {
        $script:deleted = [System.Collections.Generic.List[string]]::new()
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { $script:deleted.Add($Path) } -ParameterFilter { $Method -eq 'Delete' }

        Get-ProxmoxFirewallGroup webservers -Connection $connection | Remove-ProxmoxFirewallGroup -Force -Connection $connection -Confirm:$false

        $script:deleted | Should -Be @(
            '/cluster/firewall/groups/webservers/1'
            '/cluster/firewall/groups/webservers/0'
            '/cluster/firewall/groups/webservers'
        )
    }

    It 'does nothing with -WhatIf' {
        Remove-ProxmoxFirewallGroup -Name webservers -Force -Connection $connection -WhatIf

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 0 -Exactly -ParameterFilter { $Method -eq 'Delete' }
    }
}
