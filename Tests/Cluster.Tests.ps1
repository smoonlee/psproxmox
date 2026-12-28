BeforeAll {
    Import-Module "$PSScriptRoot/../PSProxmox.psd1" -Force
    $script:connection = [pscustomobject]@{ PSTypeName = 'PSProxmox.Connection'; Id = 'test'; DefaultNode = 'pve01' }
}

Describe 'Resource pools' {
    Context 'Get-ProxmoxPool' {
        BeforeEach {
            Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
                @(
                    [pscustomobject]@{ poolid = 'prod'; comment = 'Production' }
                    [pscustomobject]@{ poolid = 'lab' }
                )
            } -ParameterFilter { $Method -eq 'Get' -and $Path -eq '/pools' -and -not $Query }
            Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
                [pscustomobject]@{
                    poolid = 'prod'
                    comment = 'Production'
                    members = @(
                        [pscustomobject]@{ id = 'qemu/101'; type = 'qemu'; vmid = 101; name = 'web01'; node = 'pve01' }
                        [pscustomobject]@{ id = 'lxc/200'; type = 'lxc'; vmid = 200; name = 'dns01'; node = 'pve02' }
                        [pscustomobject]@{ id = 'storage/pve01/local-zfs'; type = 'storage'; storage = 'local-zfs'; node = 'pve01' }
                        [pscustomobject]@{ id = 'storage/pve02/local-zfs'; type = 'storage'; storage = 'local-zfs'; node = 'pve02' }
                    )
                }
            } -ParameterFilter { $Method -eq 'Get' -and $Path -eq '/pools' -and $Query.poolid -eq 'prod' }
        }

        It 'filters by wildcard and reads members of each matching pool' {
            $pool = Get-ProxmoxPool -Name 'pr*' -Connection $connection

            $pool.PSObject.TypeNames | Should -Contain 'PSProxmox.Pool'
            $pool.Name | Should -Be 'prod'
            $pool.Comment | Should -Be 'Production'
            $pool.Members.Type | Should -Be @('vm', 'lxc', 'storage', 'storage')
            $pool.Members[0].Name | Should -Be 'web01'
            $pool.Members[1].Node | Should -Be 'pve02'
            $pool.VMIds | Should -Be @(101, 200)
            $pool.Storages | Should -Be @('local-zfs')
            $pool.Connection | Should -Be 'test'
            Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 2 -Exactly
        }

        It 'returns every pool sorted by name' {
            Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { [pscustomobject]@{ poolid = 'lab'; members = @() } } -ParameterFilter { $Query.poolid -eq 'lab' }

            $pools = @(Get-ProxmoxPool -Connection $connection)

            $pools.Name | Should -Be @('lab', 'prod')
            $pools[0].Members | Should -BeNullOrEmpty
            $pools[0].VMIds | Should -BeNullOrEmpty
        }
    }

    It 'creates a pool and returns it with -PassThru' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {} -ParameterFilter { $Method -eq 'Post' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { [pscustomobject]@{ poolid = 'dev'; comment = 'Dev'; members = @() } } -ParameterFilter { $Method -eq 'Get' }

        $pool = New-ProxmoxPool -Name dev -Comment Dev -PassThru -Connection $connection

        $pool.Name | Should -Be 'dev'
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Post' -and $Path -eq '/pools' -and $Body.poolid -eq 'dev' -and $Body.comment -eq 'Dev'
        }
    }

    It 'rejects invalid pool names' {
        { New-ProxmoxPool -Name 'bad name' -Connection $connection } | Should -Throw "*isn't a valid pool name*"
    }

    It 'deletes a pool by passing poolid in the query' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}

        Remove-ProxmoxPool -Name dev -Connection $connection -Confirm:$false

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Delete' -and $Path -eq '/pools' -and $Query.poolid -eq 'dev'
        }
    }

    It 'explains that only empty pools can be deleted' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { throw "Proxmox API request failed: pool 'dev' is not empty" }

        { Remove-ProxmoxPool -Name dev -Connection $connection -Confirm:$false } | Should -Throw '*Remove-ProxmoxPoolMember*'
    }

    It 'adds piped guests and storage with one request' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}
        $guests = @(
            [pscustomobject]@{ VMId = 101; Name = 'web01' }
            [pscustomobject]@{ VMId = 102; Name = 'web02' }
            [pscustomobject]@{ VMId = 101; Name = 'web01' }
        )

        $guests | Add-ProxmoxPoolMember -Name prod -Storage local-zfs -AllowMove -Connection $connection

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Put' -and $Path -eq '/pools' -and $Body.poolid -eq 'prod' -and
            ($Body.vms -join ',') -eq '101,102' -and ($Body.storage -join ',') -eq 'local-zfs' -and $Body['allow-move'] -eq $true -and
            -not $Body.ContainsKey('delete')
        }
    }

    It 'adds storage only, without sending vms' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}

        Add-ProxmoxPoolMember -Name prod -Storage local-zfs -Connection $connection

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            -not $Body.ContainsKey('vms') -and -not $Body.ContainsKey('allow-move') -and $Body.storage -eq 'local-zfs'
        }
    }

    It 'requires at least one member' {
        { Add-ProxmoxPoolMember -Name prod -Connection $connection } | Should -Throw '*-VMId*-Storage*'
    }

    It 'removes members with delete=1' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}

        Remove-ProxmoxPoolMember -Name prod -VMId 101, 102 -Connection $connection

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Put' -and $Path -eq '/pools' -and ($Body.vms -join ',') -eq '101,102' -and $Body.delete -eq $true
        }
    }

    It 'does not change the pool with -WhatIf' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}

        Add-ProxmoxPoolMember -Name prod -VMId 101 -Connection $connection -WhatIf

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 0 -Exactly
    }
}

Describe 'High availability' {
    It 'lists HA resources as PSProxmox.HAResource objects' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @(
                [pscustomobject]@{ sid = 'ct:200'; type = 'ct'; state = 'stopped'; max_restart = 2; max_relocate = 0; comment = 'dns'; failback = 0 }
                [pscustomobject]@{ sid = 'vm:101'; type = 'vm' }
            )
        } -ParameterFilter { $Method -eq 'Get' -and $Path -eq '/cluster/ha/resources' }

        $resources = @(Get-ProxmoxHAResource -Connection $connection)

        $resources.Sid | Should -Be @('vm:101', 'ct:200')
        $resources[0].PSObject.TypeNames | Should -Contain 'PSProxmox.HAResource'
        $resources[0].GuestType | Should -Be 'VM'
        $resources[0].State | Should -Be 'started'
        $resources[0].MaxRestart | Should -Be 1
        $resources[0].Failback | Should -BeNullOrEmpty
        $resources[1].GuestType | Should -Be 'Container'
        $resources[1].VMId | Should -Be 200
        $resources[1].MaxRestart | Should -Be 2
        $resources[1].MaxRelocate | Should -Be 0
        $resources[1].Failback | Should -BeFalse
        $resources[1].Comment | Should -Be 'dns'
    }

    It 'filters by guest type on the server and by VMId locally' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { @([pscustomobject]@{ sid = 'ct:200'; type = 'ct' }, [pscustomobject]@{ sid = 'ct:201'; type = 'ct' }) }

        (Get-ProxmoxHAResource -VMId 201 -GuestType Container -Connection $connection).Sid | Should -Be 'ct:201'

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -ParameterFilter { $Query.type -eq 'ct' }
    }

    It 'adds a VM with explicit settings' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {} -ParameterFilter { $Method -eq 'Post' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { [pscustomobject]@{ sid = 'vm:101'; type = 'vm'; state = 'started' } } -ParameterFilter { $Method -eq 'Get' }

        $resource = Add-ProxmoxHAResource -VMId 101 -GuestType VM -MaxRestart 3 -MaxRelocate 2 -Failback $false -Comment 'web' -PassThru -Connection $connection

        $resource.Sid | Should -Be 'vm:101'
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Post' -and $Path -eq '/cluster/ha/resources' -and $Body.sid -eq 'vm:101' -and $Body.state -eq 'started' -and
            $Body.max_restart -eq 3 -and $Body.max_relocate -eq 2 -and $Body.failback -eq $false -and $Body.comment -eq 'web'
        }
    }

    It 'adds piped guests, letting Proxmox detect the type when -GuestType is omitted' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}

        [pscustomobject]@{ VMId = 200 }, [pscustomobject]@{ VMId = 201 } | Add-ProxmoxHAResource -State Stopped -Connection $connection
        Add-ProxmoxHAResource -VMId 202 -GuestType Container -Connection $connection

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Body.sid -eq '200' -and $Body.state -eq 'stopped' -and -not $Body.ContainsKey('max_restart') }
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Body.sid -eq '201' }
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Body.sid -eq 'ct:202' }
    }

    It 'changes only the bound settings of a piped HA resource and clears an empty comment' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}

        [pscustomobject]@{ Sid = 'ct:200'; VMId = 200 } | Set-ProxmoxHAResource -State Disabled -Comment '' -Connection $connection

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Put' -and $Path -eq '/cluster/ha/resources/ct%3A200' -and $Body.state -eq 'disabled' -and $Body.delete -eq 'comment' -and
            -not $Body.ContainsKey('max_restart') -and -not $Body.ContainsKey('comment') -and $Body.Count -eq 2
        }
    }

    It 'skips the request when no settings are given' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}

        Set-ProxmoxHAResource -VMId 101 -Connection $connection

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 0 -Exactly
    }

    It 'requires a VMId or Sid' {
        { Set-ProxmoxHAResource -State Started -Connection $connection } | Should -Throw '*-VMId*-Sid*'
        { Remove-ProxmoxHAResource -Sid 'foo:1' -Connection $connection -Confirm:$false } | Should -Throw "*isn't an HA resource ID*"
    }

    It 'removes an HA resource by VMId or Sid' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}

        Remove-ProxmoxHAResource -VMId 101 -Connection $connection -Confirm:$false
        [pscustomobject]@{ Sid = 'vm:102'; VMId = 102 } | Remove-ProxmoxHAResource -Connection $connection -Confirm:$false

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Method -eq 'Delete' -and $Path -eq '/cluster/ha/resources/101' }
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Method -eq 'Delete' -and $Path -eq '/cluster/ha/resources/vm%3A102' }
    }

    It 'returns HA manager status entries and filters by type' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @(
                [pscustomobject]@{ id = 'quorum'; type = 'quorum'; node = 'pve01'; status = 'OK'; quorate = 1 }
                [pscustomobject]@{ id = 'master'; type = 'master'; node = 'pve01'; status = 'pve01 (active, Mon Dec 28 19:00:00 2026)'; timestamp = 1798484400 }
                [pscustomobject]@{ id = 'lrm:pve01'; type = 'lrm'; node = 'pve01'; status = 'pve01 (active, ...)'; state = 'active'; timestamp = 1798484400 }
                [pscustomobject]@{ id = 'service:vm:101'; type = 'service'; sid = 'vm:101'; node = 'pve01'; state = 'started'; crm_state = 'started'; request_state = 'started'; max_restart = 1; max_relocate = 1; status = 'started' }
            )
        } -ParameterFilter { $Method -eq 'Get' -and $Path -eq '/cluster/ha/status/current' }

        $all = @(Get-ProxmoxHAStatus -Connection $connection)
        $all.Type | Should -Be @('Quorum', 'Master', 'LRM', 'Service')
        $all[0].PSObject.TypeNames | Should -Contain 'PSProxmox.HAStatus'
        $all[0].Quorate | Should -BeTrue
        $all[1].Timestamp | Should -Be ([DateTimeOffset]::FromUnixTimeSeconds(1798484400).LocalDateTime)

        $service = Get-ProxmoxHAStatus -Type Service -Connection $connection
        $service.VMId | Should -Be 101
        $service.State | Should -Be 'started'
        $service.RequestedState | Should -Be 'started'
        $service.CrmState | Should -Be 'started'
        $service.Quorate | Should -BeNullOrEmpty
    }
}

Describe 'Storage replication' {
    BeforeEach {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @(
                [pscustomobject]@{ id = '101-1'; guest = 101; jobnum = 1; type = 'local'; target = 'pve03'; schedule = '*/5'; rate = 12.5; disable = 1; comment = 'second'; source = 'pve01' }
                [pscustomobject]@{ id = '101-0'; guest = 101; jobnum = 0; type = 'local'; target = 'pve02' }
                [pscustomobject]@{ id = '200-0'; guest = 200; jobnum = 0; type = 'local'; target = 'pve01' }
            )
        } -ParameterFilter { $Method -eq 'Get' -and $Path -eq '/cluster/replication' }
    }

    It 'lists jobs sorted by guest and job number' {
        $jobs = @(Get-ProxmoxReplicationJob -Connection $connection)

        $jobs.Id | Should -Be @('101-0', '101-1', '200-0')
        $jobs[0].PSObject.TypeNames | Should -Contain 'PSProxmox.ReplicationJob'
        $jobs[0].Schedule | Should -Be '*/15'
        $jobs[0].Enabled | Should -BeTrue
        $jobs[0].RateLimitMbps | Should -BeNullOrEmpty
        $jobs[1].VMId | Should -Be 101
        $jobs[1].TargetNode | Should -Be 'pve03'
        $jobs[1].RateLimitMbps | Should -Be 12.5
        $jobs[1].Enabled | Should -BeFalse
        $jobs[1].Comment | Should -Be 'second'
        $jobs[1].LastSync | Should -BeNullOrEmpty
    }

    It 'filters by VMId and Id' {
        (Get-ProxmoxReplicationJob -VMId 200 -Connection $connection).Id | Should -Be '200-0'
        (Get-ProxmoxReplicationJob -Id '101-1' -Connection $connection).TargetNode | Should -Be 'pve03'
    }

    It 'merges sync status from every online node with -IncludeStatus' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @([pscustomobject]@{ node = 'pve01'; status = 'online' }, [pscustomobject]@{ node = 'pve02'; status = 'offline' })
        } -ParameterFilter { $Path -eq '/nodes' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @([pscustomobject]@{ id = '101-0'; source = 'pve01'; last_sync = 1798484400; next_sync = 1798485300; last_try = 1798484400; duration = 4.5; fail_count = 2; error = 'boom' })
        } -ParameterFilter { $Path -eq '/nodes/pve01/replication' }

        $job = Get-ProxmoxReplicationJob -Id '101-0' -IncludeStatus -Connection $connection

        $job.SourceNode | Should -Be 'pve01'
        $job.LastSync | Should -Be ([DateTimeOffset]::FromUnixTimeSeconds(1798484400).LocalDateTime)
        $job.NextSync | Should -Be ([DateTimeOffset]::FromUnixTimeSeconds(1798485300).LocalDateTime)
        $job.Duration | Should -Be ([timespan]::FromSeconds(4.5))
        $job.FailCount | Should -Be 2
        $job.Error | Should -Be 'boom'
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 0 -Exactly -ParameterFilter { $Path -eq '/nodes/pve02/replication' }
    }

    It 'creates a job with the first free job number' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {} -ParameterFilter { $Method -eq 'Post' }

        [pscustomobject]@{ VMId = 101 } | New-ProxmoxReplicationJob -TargetNode pve04 -RateLimitMbps 50.5 -Comment 'dr' -Disabled -Connection $connection
        New-ProxmoxReplicationJob -VMId 300 -TargetNode pve02 -Connection $connection

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Post' -and $Path -eq '/cluster/replication' -and $Body.id -eq '101-2' -and $Body.type -eq 'local' -and $Body.target -eq 'pve04' -and
            $Body.schedule -eq '*/15' -and $Body.rate -eq '50.5' -and $Body.comment -eq 'dr' -and $Body.disable -eq $true
        }
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Post' -and $Body.id -eq '300-0' -and -not $Body.ContainsKey('rate') -and -not $Body.ContainsKey('disable')
        }
    }

    It 'returns the new job with -PassThru' {
        $script:created = $null
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { $script:created = $Body } -ParameterFilter { $Method -eq 'Post' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @([pscustomobject]@{ id = '200-0'; guest = 200; jobnum = 0; target = 'pve01' })
            if ($script:created) { [pscustomobject]@{ id = $script:created.id; guest = 200; jobnum = 1; target = $script:created.target; schedule = $script:created.schedule } }
        } -ParameterFilter { $Method -eq 'Get' -and $Path -eq '/cluster/replication' }

        $job = New-ProxmoxReplicationJob -VMId 200 -TargetNode pve02 -Schedule '0 2 * * *' -Connection $connection -PassThru

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Body.id -eq '200-1' -and $Body.schedule -eq '0 2 * * *' }
        $job.Id | Should -Be '200-1'
        $job.TargetNode | Should -Be 'pve02'
        $job.Schedule | Should -Be '0 2 * * *'
    }

    It 'deletes piped jobs with force and keep flags' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {} -ParameterFilter { $Method -eq 'Delete' }

        Get-ProxmoxReplicationJob -VMId 200 -Connection $connection | Remove-ProxmoxReplicationJob -Force -KeepVolumes -Connection $connection -Confirm:$false
        Remove-ProxmoxReplicationJob -Id '101-0' -Connection $connection -Confirm:$false

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Delete' -and $Path -eq '/cluster/replication/200-0' -and $Query.force -eq 1 -and $Query.keep -eq 1
        }
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Delete' -and $Path -eq '/cluster/replication/101-0' -and $Query.Count -eq 0
        }
    }

    It 'rejects malformed job IDs' {
        { Remove-ProxmoxReplicationJob -Id 'abc' -Connection $connection -Confirm:$false } | Should -Throw "*isn't a replication job ID*"
    }
}

Describe 'SDN' {
    It 'lists zones with pending state and filters by name' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @(
                [pscustomobject]@{ zone = 'lab'; type = 'vlan'; bridge = 'vmbr0'; mtu = 1500; nodes = 'pve01,pve02' }
                [pscustomobject]@{ zone = 'zvx'; state = 'new'; pending = [pscustomobject]@{ type = 'vxlan'; peers = '10.0.0.1,10.0.0.2'; mtu = 1450 } }
                [pscustomobject]@{ zone = 'other'; type = 'simple' }
            )
        } -ParameterFilter { $Method -eq 'Get' -and $Path -eq '/cluster/sdn/zones' }

        $zones = @(Get-ProxmoxSdnZone -Name '[lz]*' -Pending -Connection $connection)

        $zones.Name | Should -Be @('lab', 'zvx')
        $zones[0].PSObject.TypeNames | Should -Contain 'PSProxmox.SdnZone'
        $zones[0].Type | Should -Be 'Vlan'
        $zones[0].Bridge | Should -Be 'vmbr0'
        $zones[0].Mtu | Should -Be 1500
        $zones[0].Nodes | Should -Be @('pve01', 'pve02')
        $zones[0].PendingState | Should -BeNullOrEmpty
        $zones[1].Type | Should -Be 'Vxlan'
        $zones[1].Peers | Should -Be @('10.0.0.1', '10.0.0.2')
        $zones[1].Mtu | Should -Be 1450
        $zones[1].PendingState | Should -Be 'new'
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -ParameterFilter { $Query.pending -eq 1 }

        (Get-ProxmoxSdnZone -Name 'z*' -Type Vxlan -Connection $connection).Name | Should -Be 'zvx'
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -ParameterFilter { $Query.type -eq 'vxlan' -and -not $Query.ContainsKey('pending') }
    }

    It 'creates a VLAN zone with its bridge, MTU, nodes, and extra options' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {} -ParameterFilter { $Method -eq 'Post' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { [pscustomobject]@{ zone = 'lab'; state = 'new'; pending = [pscustomobject]@{ type = 'vlan'; bridge = 'vmbr0' } } } -ParameterFilter { $Method -eq 'Get' }

        $zone = New-ProxmoxSdnZone -Name lab -Type Vlan -Bridge vmbr0 -Mtu 9000 -Nodes pve01, pve02 -Options @{ dhcp = 'dnsmasq' } -PassThru -Connection $connection

        $zone.Bridge | Should -Be 'vmbr0'
        $zone.PendingState | Should -Be 'new'
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Post' -and $Path -eq '/cluster/sdn/zones' -and $Body.zone -eq 'lab' -and $Body.type -eq 'vlan' -and $Body.bridge -eq 'vmbr0' -and
            $Body.mtu -eq 9000 -and ($Body.nodes -join ',') -eq 'pve01,pve02' -and $Body.dhcp -eq 'dnsmasq'
        }
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -ParameterFilter { $Method -eq 'Get' -and $Query.pending -eq 1 }
    }

    It 'creates a simple zone with only zone and type' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}

        New-ProxmoxSdnZone -Name simple1 -Type Simple -Connection $connection

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Body.Count -eq 2 -and $Body.type -eq 'simple' }
    }

    It 'creates a VXLAN zone with peers' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}

        New-ProxmoxSdnZone -Name vx1 -Type Vxlan -Peers 10.0.0.1, 10.0.0.2 -Connection $connection

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { ($Body.peers -join ',') -eq '10.0.0.1,10.0.0.2' }
    }

    It 'validates zone type requirements before calling Proxmox' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}

        { New-ProxmoxSdnZone -Name lab -Type Vlan -Connection $connection } | Should -Throw '*needs -Bridge*'
        { New-ProxmoxSdnZone -Name lab -Type Qinq -Bridge vmbr0 -Connection $connection } | Should -Throw '*needs -Tag*'
        { New-ProxmoxSdnZone -Name lab -Type Vxlan -Connection $connection } | Should -Throw '*needs -Peers*'
        { New-ProxmoxSdnZone -Name lab -Type Evpn -Controller evpn1 -Connection $connection } | Should -Throw '*vrf-vxlan*'
        { New-ProxmoxSdnZone -Name lab -Type Simple -Options @{ zone = 'x' } -Connection $connection } | Should -Throw '*-Name and -Type*'
        { New-ProxmoxSdnZone -Name 'Lab_Zone1' -Type Simple -Connection $connection } | Should -Throw "*isn't a valid SDN zone name*"
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 0 -Exactly
    }

    It 'deletes zones and vnets' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}

        Remove-ProxmoxSdnZone -Name lab -Connection $connection -Confirm:$false
        [pscustomobject]@{ Name = 'vnet10'; Zone = 'lab' } | Remove-ProxmoxSdnVnet -Connection $connection -Confirm:$false

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Method -eq 'Delete' -and $Path -eq '/cluster/sdn/zones/lab' }
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Method -eq 'Delete' -and $Path -eq '/cluster/sdn/vnets/vnet10' }
    }

    It 'lists vnets filtered by zone' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @(
                [pscustomobject]@{ vnet = 'vnet20'; zone = 'lab'; tag = 20; alias = 'Servers'; vlanaware = 1 }
                [pscustomobject]@{ vnet = 'vnet10'; zone = 'lab'; tag = 10 }
                [pscustomobject]@{ vnet = 'vx1'; state = 'new'; pending = [pscustomobject]@{ zone = 'vx'; tag = 100000 } }
            )
        } -ParameterFilter { $Method -eq 'Get' -and $Path -eq '/cluster/sdn/vnets' }

        $vnets = @(Get-ProxmoxSdnVnet -Zone lab -Connection $connection)

        $vnets.Name | Should -Be @('vnet10', 'vnet20')
        $vnets[0].PSObject.TypeNames | Should -Contain 'PSProxmox.SdnVnet'
        $vnets[0].VlanAware | Should -BeFalse
        $vnets[1].Tag | Should -Be 20
        $vnets[1].Alias | Should -Be 'Servers'
        $vnets[1].VlanAware | Should -BeTrue

        $pending = Get-ProxmoxSdnVnet -Name 'vx*' -Pending -Connection $connection
        $pending.Zone | Should -Be 'vx'
        $pending.Tag | Should -Be 100000
        $pending.PendingState | Should -Be 'new'
    }

    It 'creates a vnet' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {} -ParameterFilter { $Method -eq 'Post' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { [pscustomobject]@{ vnet = 'vnet20'; zone = 'lab'; tag = 20 } } -ParameterFilter { $Method -eq 'Get' }

        $vnet = New-ProxmoxSdnVnet -Name vnet20 -Zone lab -Tag 20 -Alias Servers -VlanAware -IsolatePorts -PassThru -Connection $connection

        $vnet.Name | Should -Be 'vnet20'
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Post' -and $Path -eq '/cluster/sdn/vnets' -and $Body.vnet -eq 'vnet20' -and $Body.zone -eq 'lab' -and $Body.tag -eq 20 -and
            $Body.alias -eq 'Servers' -and $Body.vlanaware -eq $true -and $Body['isolate-ports'] -eq $true
        }
    }

    It 'applies pending changes and returns the UPID' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { 'UPID:pve02:1:reloadnetworkall::root@pam:' }

        Submit-ProxmoxSdnChange -Connection $connection | Should -Be 'UPID:pve02:1:reloadnetworkall::root@pam:'

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Method -eq 'Put' -and $Path -eq '/cluster/sdn' }
    }

    It 'waits for the apply task on the node in the UPID' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { 'UPID:pve02:1:reloadnetworkall::root@pam:' }
        Mock Wait-ProxmoxTaskInternal -ModuleName PSProxmox { [pscustomobject]@{ exitstatus = 'OK' } }

        (Submit-ProxmoxSdnChange -Wait -TimeoutSeconds 30 -Connection $connection).exitstatus | Should -Be 'OK'

        Should -Invoke Wait-ProxmoxTaskInternal -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Node -eq 'pve02' -and $TimeoutSeconds -eq 30 }
    }

    It 'does not apply with -WhatIf' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}

        Submit-ProxmoxSdnChange -Connection $connection -WhatIf

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 0 -Exactly
    }
}
