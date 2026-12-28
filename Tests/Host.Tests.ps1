BeforeAll {
    Import-Module "$PSScriptRoot/../PSProxmox.psd1" -Force
    $script:connection = [pscustomobject]@{ PSTypeName = 'PSProxmox.Connection'; Id = 'test'; DefaultNode = 'pve01' }
}

Describe 'New-ProxmoxStorage' {
    BeforeEach {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { [pscustomobject]@{ storage = $Body.storage; type = $Body.type } } -ParameterFilter { $Method -eq 'Post' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            [pscustomobject]@{ type = 'nfs'; server = '10.0.0.5'; export = '/srv/pve'; path = '/mnt/pve/nas'; content = 'iso,backup'; nodes = 'pve01,pve02'; digest = 'abc' }
        } -ParameterFilter { $Method -eq 'Get' }
    }

    It 'creates NFS storage and returns it with -PassThru' {
        $result = New-ProxmoxStorage -Connection $connection -Name nas -Type Nfs -Server 10.0.0.5 -Export /srv/pve -Content iso, backup -Nodes pve01, pve02 -PassThru

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Post' -and $Path -eq '/storage' -and $Body.storage -eq 'nas' -and $Body.type -eq 'nfs' -and $Body.server -eq '10.0.0.5' -and
            $Body.export -eq '/srv/pve' -and ($Body.content -join ',') -eq 'iso,backup' -and ($Body.nodes -join ',') -eq 'pve01,pve02' -and -not $Body.ContainsKey('path')
        }
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Method -eq 'Get' -and $Path -eq '/storage/nas' }
        $result.PSObject.TypeNames | Should -Contain 'PSProxmox.StorageConfig'
        $result.Name | Should -Be 'nas'
        $result.Type | Should -Be 'nfs'
        $result.Content | Should -Be @('iso', 'backup')
        $result.Nodes | Should -Be @('pve01', 'pve02')
        $result.Enabled | Should -BeTrue
        $result.Path | Should -Be '/mnt/pve/nas'
        $result.Connection | Should -Be 'test'
    }

    It 'maps <Type> to the API type <ApiType>' -TestCases @(
        @{ Type = 'Dir'; ApiType = 'dir'; Extra = @{ Path = '/data' }; Key = 'path'; Value = '/data' }
        @{ Type = 'Lvm'; ApiType = 'lvm'; Extra = @{ VolumeGroup = 'vg0' }; Key = 'vgname'; Value = 'vg0' }
        @{ Type = 'LvmThin'; ApiType = 'lvmthin'; Extra = @{ VolumeGroup = 'pve'; ThinPool = 'data' }; Key = 'thinpool'; Value = 'data' }
        @{ Type = 'ZfsPool'; ApiType = 'zfspool'; Extra = @{ Pool = 'tank/vm' }; Key = 'pool'; Value = 'tank/vm' }
        @{ Type = 'Rbd'; ApiType = 'rbd'; Extra = @{ Pool = 'rbd'; Monitors = @('10.0.0.1', '10.0.0.2') }; Key = 'monhost'; Value = '10.0.0.1 10.0.0.2' }
        @{ Type = 'CephFs'; ApiType = 'cephfs'; Extra = @{}; Key = 'type'; Value = 'cephfs' }
        @{ Type = 'Iscsi'; ApiType = 'iscsi'; Extra = @{ Portal = '10.0.0.9'; Target = 'iqn.2024-01.lab:t1' }; Key = 'target'; Value = 'iqn.2024-01.lab:t1' }
    ) {
        New-ProxmoxStorage -Connection $connection -Name s1 -Type $Type @Extra | Should -BeNullOrEmpty

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Body.type -eq $ApiType -and $Body[$Key] -eq $Value }
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 0 -Exactly -ParameterFilter { $Method -eq 'Get' }
    }

    It 'sends the CIFS credential and domain' {
        $credential = [pscredential]::new('backup', ([System.Net.NetworkCredential]::new('', 'S3cret!').SecurePassword))

        New-ProxmoxStorage -Connection $connection -Name smb -Type Cifs -Server fs01 -Share pve -Credential $credential -Domain LAB -Shared -Disabled

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Body.type -eq 'cifs' -and $Body.share -eq 'pve' -and $Body.username -eq 'backup' -and $Body.password -eq 'S3cret!' -and $Body.domain -eq 'LAB' -and $Body.shared -eq $true -and $Body.disable -eq $true
        }
    }

    It 'sends the PBS settings and passes extra options through' {
        $credential = [pscredential]::new('pve@pbs!backup', ([System.Net.NetworkCredential]::new('', 'token').SecurePassword))

        New-ProxmoxStorage -Connection $connection -Name pbs -Type Pbs -Server pbs01 -Datastore main -Credential $credential -Fingerprint 'AA:BB' -Namespace lab -Options @{ port = 8008 }

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Body.type -eq 'pbs' -and $Body.datastore -eq 'main' -and $Body.username -eq 'pve@pbs!backup' -and $Body.fingerprint -eq 'AA:BB' -and $Body.namespace -eq 'lab' -and $Body.port -eq 8008
        }
    }

    It 'throws when <Type> storage is missing <Message>' -TestCases @(
        @{ Type = 'Dir'; Extra = @{}; Message = '-Path' }
        @{ Type = 'Nfs'; Extra = @{ Server = 'nas' }; Message = '-Export' }
        @{ Type = 'Cifs'; Extra = @{ Share = 'x' }; Message = '-Server' }
        @{ Type = 'LvmThin'; Extra = @{ VolumeGroup = 'pve' }; Message = '-ThinPool' }
        @{ Type = 'ZfsPool'; Extra = @{}; Message = '-Pool' }
        @{ Type = 'Pbs'; Extra = @{ Server = 'pbs'; Datastore = 'main' }; Message = '-Credential' }
        @{ Type = 'Iscsi'; Extra = @{ Portal = 'p' }; Message = '-Target' }
    ) {
        { New-ProxmoxStorage -Connection $connection -Name s1 -Type $Type @Extra } | Should -Throw "*requires*$Message*"
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 0 -Exactly
    }

    It 'rejects parameters that do not apply to the storage type' {
        { New-ProxmoxStorage -Connection $connection -Name s1 -Type Dir -Path /data -Server nas } | Should -Throw "*-Server can't be used with Dir storage*"
    }

    It 'rejects options that clash with parameters' {
        { New-ProxmoxStorage -Connection $connection -Name s1 -Type Dir -Path /data -Options @{ path = '/other' } } | Should -Throw "*'path'*already set*"
    }

    It 'does nothing with -WhatIf' {
        New-ProxmoxStorage -Connection $connection -Name s1 -Type Dir -Path /data -WhatIf
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 0 -Exactly
    }
}

Describe 'Set-ProxmoxStorage' {
    BeforeEach {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {} -ParameterFilter { $Method -eq 'Put' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { [pscustomobject]@{ type = 'dir'; path = '/data'; content = 'images'; disable = 1 } } -ParameterFilter { $Method -eq 'Get' }
    }

    It 'changes only the bound settings' {
        $result = Set-ProxmoxStorage -Connection $connection -Name data -Content images, rootdir -Disabled $true -PassThru

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Put' -and $Path -eq '/storage/data' -and ($Body.content -join ',') -eq 'images,rootdir' -and $Body.disable -eq $true -and
            -not $Body.ContainsKey('nodes') -and -not $Body.ContainsKey('delete')
        }
        $result.Name | Should -Be 'data'
        $result.Enabled | Should -BeFalse
    }

    It 'clears node restrictions with an empty list and removes options set to $null' {
        Set-ProxmoxStorage -Connection $connection -Name data -Nodes @() -Enabled $true -Options @{ 'prune-backups' = $null; bwlimit = 'default=100' }

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Body.delete -eq 'nodes,prune-backups' -and $Body.disable -eq $false -and $Body.bwlimit -eq 'default=100'
        }
    }

    It 'accepts storage piped from Get-ProxmoxStorage' {
        [pscustomobject]@{ storage = 'local'; type = 'dir' } | Set-ProxmoxStorage -Connection $connection -Nodes pve01

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Path -eq '/storage/local' -and $Body.nodes -eq 'pve01' }
    }

    It 'throws when both -Enabled and -Disabled are used' {
        { Set-ProxmoxStorage -Connection $connection -Name data -Enabled $true -Disabled $true } | Should -Throw '*either -Enabled or -Disabled*'
    }

    It 'does not call the API when nothing is specified' {
        Set-ProxmoxStorage -Connection $connection -Name data
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 0 -Exactly
    }
}

Describe 'Remove-ProxmoxStorage' {
    It 'deletes the storage definition' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}

        Remove-ProxmoxStorage -Connection $connection -Name nas -Confirm:$false

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Method -eq 'Delete' -and $Path -eq '/storage/nas' }
    }

    It 'asks for confirmation by default' {
        (Get-Command Remove-ProxmoxStorage).ScriptBlock.Attributes.Where({ $_ -is [System.Management.Automation.CmdletBindingAttribute] }).ConfirmImpact | Should -Be 'High'
    }
}

Describe 'Get-ProxmoxNetworkInterface' {
    BeforeEach {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @(
                [pscustomobject]@{ iface = 'vmbr0'; type = 'bridge'; active = 1; autostart = 1; method = 'static'; cidr = '10.0.0.10/24'; address = '10.0.0.10'; netmask = '24'; gateway = '10.0.0.1'; bridge_ports = 'eno1'; bridge_vlan_aware = 1; comments = "Management`n" }
                [pscustomobject]@{ iface = 'eno1'; type = 'eth'; active = 1; method = 'manual'; exists = 1 }
                [pscustomobject]@{ iface = 'bond0'; type = 'bond'; slaves = 'eno2 eno3'; bond_mode = '802.3ad'; method = 'manual'; mtu = 9000 }
                [pscustomobject]@{ iface = 'vmbr0.20'; type = 'vlan'; method = 'static'; address = '10.0.20.5'; netmask = '255.255.255.0'; autostart = 1 }
                [pscustomobject]@{ iface = 'vlan30'; type = 'vlan'; 'vlan-raw-device' = 'bond0'; method = 'manual' }
            )
        } -ParameterFilter { $Path -eq '/nodes/pve01/network' }
    }

    It 'returns friendly interface objects' {
        $interfaces = @(Get-ProxmoxNetworkInterface -Connection $connection)

        $interfaces.Name | Should -Be @('bond0', 'eno1', 'vlan30', 'vmbr0', 'vmbr0.20')
        $bridge = $interfaces | Where-Object Name -EQ 'vmbr0'
        $bridge.PSObject.TypeNames | Should -Contain 'PSProxmox.NetworkInterface'
        $bridge.Type | Should -Be 'bridge'
        $bridge.Active | Should -BeTrue
        $bridge.Autostart | Should -BeTrue
        $bridge.CIDR | Should -Be '10.0.0.10/24'
        $bridge.Gateway | Should -Be '10.0.0.1'
        $bridge.BridgePorts | Should -Be @('eno1')
        $bridge.VlanAware | Should -BeTrue
        $bridge.Comment | Should -Be 'Management'
        $bridge.Node | Should -Be 'pve01'
        $bridge.Connection | Should -Be 'test'

        $bond = $interfaces | Where-Object Name -EQ 'bond0'
        $bond.BondSlaves | Should -Be @('eno2', 'eno3')
        $bond.BondMode | Should -Be '802.3ad'
        $bond.Mtu | Should -Be 9000
        $bond.Active | Should -BeFalse

        $dotted = $interfaces | Where-Object Name -EQ 'vmbr0.20'
        $dotted.VlanId | Should -Be 20
        $dotted.VlanRawDevice | Should -Be 'vmbr0'
        $dotted.CIDR | Should -Be '10.0.20.5/24'

        $named = $interfaces | Where-Object Name -EQ 'vlan30'
        $named.VlanId | Should -Be 30
        $named.VlanRawDevice | Should -Be 'bond0'
    }

    It 'filters by type on the server and by name with wildcards' {
        $interfaces = @(Get-ProxmoxNetworkInterface -Connection $connection -Type vlan -Name 'vmbr*')

        $interfaces.Name | Should -Be @('vmbr0', 'vmbr0.20')
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Method -eq 'Get' -and $Query.type -eq 'vlan' }
    }
}

Describe 'New-ProxmoxNetworkBridge' {
    BeforeEach {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {} -ParameterFilter { $Method -eq 'Post' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { [pscustomobject]@{ type = 'bridge'; bridge_ports = 'eno2 eno3'; autostart = 1; method = 'manual' } } -ParameterFilter { $Method -eq 'Get' }
    }

    It 'creates a bridge with space-separated ports' {
        $result = New-ProxmoxNetworkBridge -Connection $connection -Node pve02 -Name vmbr1 -Ports eno2, eno3 -CIDR 10.1.0.2/24 -Gateway 10.1.0.1 -CIDR6 2001:db8::2/64 -Gateway6 2001:db8::1 -VlanAware -Comment 'Lab' -Mtu 9000 -PassThru

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Post' -and $Path -eq '/nodes/pve02/network' -and $Body.iface -eq 'vmbr1' -and $Body.type -eq 'bridge' -and $Body.bridge_ports -eq 'eno2 eno3' -and
            $Body.cidr -eq '10.1.0.2/24' -and $Body.gateway -eq '10.1.0.1' -and $Body.cidr6 -eq '2001:db8::2/64' -and $Body.gateway6 -eq '2001:db8::1' -and
            $Body.bridge_vlan_aware -eq $true -and $Body.autostart -eq $true -and $Body.comments -eq 'Lab' -and $Body.mtu -eq 9000
        }
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Method -eq 'Get' -and $Path -eq '/nodes/pve02/network/vmbr1' }
        $result.Name | Should -Be 'vmbr1'
        $result.BridgePorts | Should -Be @('eno2', 'eno3')
    }

    It 'creates a bridge without ports and with autostart off' {
        New-ProxmoxNetworkBridge -Connection $connection -Name vmbr9 -Autostart $false

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Path -eq '/nodes/pve01/network' -and $Body.autostart -eq $false -and -not $Body.ContainsKey('bridge_ports') -and -not $Body.ContainsKey('bridge_vlan_aware')
        }
    }

    It 'requires -CIDR with -Gateway' {
        { New-ProxmoxNetworkBridge -Connection $connection -Name vmbr1 -Gateway 10.0.0.1 } | Should -Throw '*-Gateway requires -CIDR*'
    }
}

Describe 'New-ProxmoxNetworkVlan' {
    BeforeEach {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}
    }

    It 'creates a dotted VLAN without extra fields' {
        New-ProxmoxNetworkVlan -Connection $connection -Name vmbr0.20 -CIDR 10.0.20.5/24 -Comment 'Storage'

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Post' -and $Path -eq '/nodes/pve01/network' -and $Body.iface -eq 'vmbr0.20' -and $Body.type -eq 'vlan' -and $Body.cidr -eq '10.0.20.5/24' -and
            $Body.comments -eq 'Storage' -and $Body.autostart -eq $true -and -not $Body.ContainsKey('vlan-raw-device') -and -not $Body.ContainsKey('vlan-id')
        }
    }

    It 'sends the raw device for vlanN names' {
        New-ProxmoxNetworkVlan -Connection $connection -Name vlan30 -RawDevice bond0

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Body['vlan-raw-device'] -eq 'bond0' -and -not $Body.ContainsKey('vlan-id') }
    }

    It 'sends the VLAN ID and raw device for custom names' {
        New-ProxmoxNetworkVlan -Connection $connection -Name mgmt -VlanId 40 -RawDevice vmbr0

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Body['vlan-id'] -eq 40 -and $Body['vlan-raw-device'] -eq 'vmbr0' }
    }

    It 'throws for <Case>' -TestCases @(
        @{ Case = 'vlanN without raw device'; Params = @{ Name = 'vlan30' }; Message = '*-RawDevice is required*' }
        @{ Case = 'custom name without VLAN ID'; Params = @{ Name = 'mgmt'; RawDevice = 'vmbr0' }; Message = '*requires -VlanId and -RawDevice*' }
        @{ Case = 'mismatched VLAN ID'; Params = @{ Name = 'vmbr0.20'; VlanId = 21 }; Message = "*doesn't match the VLAN tag 20*" }
        @{ Case = 'mismatched raw device'; Params = @{ Name = 'vmbr0.20'; RawDevice = 'vmbr1' }; Message = "*doesn't match the device 'vmbr0'*" }
        @{ Case = 'out-of-range tag'; Params = @{ Name = 'vmbr0.5000' }; Message = '*between 1 and 4094*' }
    ) {
        { New-ProxmoxNetworkVlan -Connection $connection @Params } | Should -Throw $Message
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 0 -Exactly
    }
}

Describe 'Remove-ProxmoxNetworkInterface' {
    It 'removes interfaces piped from Get-ProxmoxNetworkInterface' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}

        [pscustomobject]@{ Name = 'vmbr0.20'; Node = 'pve02'; Connection = 'unregistered' } | Remove-ProxmoxNetworkInterface -Connection $connection -Confirm:$false
        [pscustomobject]@{ iface = 'vmbr9' } | Remove-ProxmoxNetworkInterface -Connection $connection -Confirm:$false

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Method -eq 'Delete' -and $Path -eq '/nodes/pve02/network/vmbr0.20' }
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Method -eq 'Delete' -and $Path -eq '/nodes/pve01/network/vmbr9' }
    }
}

Describe 'Submit-ProxmoxNetworkChange and Undo-ProxmoxNetworkChange' {
    BeforeEach {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { 'UPID:pve01:1:srvreload:networking:root@pam:' } -ParameterFilter { $Method -eq 'Put' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {} -ParameterFilter { $Method -eq 'Delete' }
        Mock Wait-ProxmoxTaskInternal -ModuleName PSProxmox { [pscustomobject]@{ exitstatus = 'OK' } }
    }

    It 'applies pending changes and returns the UPID' {
        Submit-ProxmoxNetworkChange -Connection $connection -Confirm:$false | Should -Be 'UPID:pve01:1:srvreload:networking:root@pam:'

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Method -eq 'Put' -and $Path -eq '/nodes/pve01/network' -and -not $Body }
        Should -Invoke Wait-ProxmoxTaskInternal -ModuleName PSProxmox -Times 0 -Exactly
    }

    It 'waits for the reload with -Wait' {
        (Submit-ProxmoxNetworkChange -Connection $connection -Node pve02 -Wait -TimeoutSeconds 60 -Confirm:$false).exitstatus | Should -Be 'OK'

        Should -Invoke Wait-ProxmoxTaskInternal -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Node -eq 'pve02' -and $TimeoutSeconds -eq 60 }
    }

    It 'does nothing with -WhatIf' {
        Submit-ProxmoxNetworkChange -Connection $connection -WhatIf
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 0 -Exactly
    }

    It 'reverts pending changes' {
        Undo-ProxmoxNetworkChange -Connection $connection -Node pve02

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Method -eq 'Delete' -and $Path -eq '/nodes/pve02/network' }
    }
}

Describe 'Restart-ProxmoxNode and Stop-ProxmoxNode' {
    BeforeEach {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}
    }

    It 'reboots nodes piped from Get-ProxmoxNode' {
        $node = [pscustomobject]@{ PSTypeName = 'PSProxmox.Node'; Name = 'pve02'; Connection = 'unregistered' }
        $node | Add-Member -MemberType AliasProperty -Name Node -Value Name

        $node | Restart-ProxmoxNode -Connection $connection -Confirm:$false

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Method -eq 'Post' -and $Path -eq '/nodes/pve02/status' -and $Body.command -eq 'reboot' }
    }

    It 'shuts down a node' {
        Stop-ProxmoxNode -Node pve03 -Connection $connection -Confirm:$false

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Path -eq '/nodes/pve03/status' -and $Body.command -eq 'shutdown' }
    }

    It 'requires -Node instead of using the default node' {
        foreach ($name in 'Restart-ProxmoxNode', 'Stop-ProxmoxNode') {
            $command = Get-Command $name
            $command.Parameters.Node.Attributes.Where({ $_ -is [System.Management.Automation.ParameterAttribute] }).Mandatory | Should -Contain $true
            $command.ScriptBlock.Attributes.Where({ $_ -is [System.Management.Automation.CmdletBindingAttribute] }).ConfirmImpact | Should -Be 'High'
        }
    }
}

Describe 'Get-ProxmoxClusterStatus' {
    It 'returns the cluster and its nodes' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @(
                [pscustomobject]@{ type = 'cluster'; id = 'cluster'; name = 'lab'; nodes = 3; quorate = 1; version = 7 }
                [pscustomobject]@{ type = 'node'; id = 'node/pve02'; name = 'pve02'; nodeid = 2; online = 0; local = 0; ip = '10.0.0.12'; level = '' }
                [pscustomobject]@{ type = 'node'; id = 'node/pve01'; name = 'pve01'; nodeid = 1; online = 1; local = 1; ip = '10.0.0.11'; level = 'c' }
            )
        } -ParameterFilter { $Method -eq 'Get' -and $Path -eq '/cluster/status' }

        $status = Get-ProxmoxClusterStatus -Connection $connection

        $status.PSObject.TypeNames | Should -Contain 'PSProxmox.ClusterStatus'
        $status.Name | Should -Be 'lab'
        $status.Quorate | Should -BeTrue
        $status.NodeCount | Should -Be 3
        $status.OnlineNodeCount | Should -Be 1
        $status.Version | Should -Be 7
        $status.IsCluster | Should -BeTrue
        $status.Nodes.Name | Should -Be @('pve01', 'pve02')
        $status.Nodes[0].PSObject.TypeNames | Should -Contain 'PSProxmox.ClusterNodeStatus'
        $status.Nodes[0].Online | Should -BeTrue
        $status.Nodes[0].Local | Should -BeTrue
        $status.Nodes[0].NodeId | Should -Be 1
        $status.Nodes[0].IP | Should -Be '10.0.0.11'
        $status.Nodes[0].Level | Should -Be 'c'
        $status.Nodes[1].Online | Should -BeFalse
        $status.Nodes[1].Level | Should -BeNullOrEmpty
    }

    It 'handles a standalone host without a cluster entry' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @([pscustomobject]@{ type = 'node'; id = 'node/pve01'; name = 'pve01'; online = 1; local = 1; ip = '10.0.0.11' })
        }

        $status = Get-ProxmoxClusterStatus -Connection $connection

        $status.Name | Should -BeNullOrEmpty
        $status.Quorate | Should -BeTrue
        $status.IsCluster | Should -BeFalse
        $status.NodeCount | Should -Be 1
        @($status.Nodes).Count | Should -Be 1
        $status.Nodes[0].NodeId | Should -BeNullOrEmpty
    }
}

Describe 'Get-ProxmoxVersion' {
    BeforeEach {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            [pscustomobject]@{ version = '9.3.1'; release = '9.3'; repoid = '0123456789abcdef'; console = 'html5' }
        }
    }

    It 'returns the version of the connected server' {
        $version = Get-ProxmoxVersion -Connection $connection

        $version.PSObject.TypeNames | Should -Contain 'PSProxmox.Version'
        $version.Node | Should -BeNullOrEmpty
        $version.Version | Should -Be '9.3.1'
        $version.Release | Should -Be '9.3'
        $version.RepositoryId | Should -Be '0123456789abcdef'
        $version.Connection | Should -Be 'test'
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Method -eq 'Get' -and $Path -eq '/version' }
    }

    It 'returns the version of each node' {
        $versions = @(Get-ProxmoxVersion -Connection $connection -Node pve01, pve02)

        $versions.Node | Should -Be @('pve01', 'pve02')
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Path -eq '/nodes/pve02/version' }
    }
}

Describe 'Get-ProxmoxNodeUpdate' {
    BeforeEach {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @(
                [pscustomobject]@{ Package = 'pve-manager'; OldVersion = '9.3.0'; Version = '9.3.1'; Priority = 'important'; Section = 'admin'; Origin = 'Proxmox'; Title = 'Proxmox VE manager'; Description = 'Long text' }
                [pscustomobject]@{ Package = 'curl'; OldVersion = '8.1'; Version = '8.2'; Priority = 'optional'; Section = 'web'; Origin = 'Debian'; Title = 'curl' }
            )
        } -ParameterFilter { $Method -eq 'Get' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { 'UPID:pve01:1:aptupdate::root@pam:' } -ParameterFilter { $Method -eq 'Post' }
        Mock Wait-ProxmoxTaskInternal -ModuleName PSProxmox { [pscustomobject]@{ exitstatus = 'OK' } }
    }

    It 'lists available updates' {
        $updates = @(Get-ProxmoxNodeUpdate -Connection $connection)

        $updates.Package | Should -Be @('curl', 'pve-manager')
        $updates[1].PSObject.TypeNames | Should -Contain 'PSProxmox.NodeUpdate'
        $updates[1].CurrentVersion | Should -Be '9.3.0'
        $updates[1].NewVersion | Should -Be '9.3.1'
        $updates[1].Priority | Should -Be 'important'
        $updates[1].Origin | Should -Be 'Proxmox'
        $updates[1].Title | Should -Be 'Proxmox VE manager'
        $updates[1].Node | Should -Be 'pve01'
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Path -eq '/nodes/pve01/apt/update' }
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 0 -Exactly -ParameterFilter { $Method -eq 'Post' }
    }

    It 'refreshes the package lists first with -Refresh' {
        Get-ProxmoxNodeUpdate -Connection $connection -Node pve02 -Refresh -TimeoutSeconds 120 | Out-Null

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Method -eq 'Post' -and $Path -eq '/nodes/pve02/apt/update' }
        Should -Invoke Wait-ProxmoxTaskInternal -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $UPID -eq 'UPID:pve01:1:aptupdate::root@pam:' -and $Node -eq 'pve02' -and $TimeoutSeconds -eq 120 }
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Method -eq 'Get' -and $Path -eq '/nodes/pve02/apt/update' }
    }
}
