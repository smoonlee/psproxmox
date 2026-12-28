BeforeAll {
    Import-Module "$PSScriptRoot/../PSProxmox.psd1" -Force

    $script:connection = [pscustomobject]@{
        PSTypeName = 'PSProxmox.Connection'
        Id = 'test'
        DefaultNode = 'pve01'
    }
}

Describe 'Snapshot commands' {
    BeforeEach {
        $script:requests = [System.Collections.Generic.List[object]]::new()
        Mock Wait-ProxmoxTaskInternal -ModuleName PSProxmox { [pscustomobject]@{ exitstatus = 'OK' } }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @(
                [pscustomobject]@{ name = 'current'; parent = 'after-update'; running = 0 }
                [pscustomobject]@{ name = 'after-update'; parent = 'clean'; snaptime = 1767000000; description = 'Patched'; vmstate = 1 }
                [pscustomobject]@{ name = 'clean'; snaptime = 1766900000 }
            )
        } -ParameterFilter { $Method -eq 'Get' -and $Path -like '*/snapshot' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            $script:requests.Add([pscustomobject]@{ Method = $Method; Path = $Path; Body = $Body })
            'UPID:pve01:snap'
        } -ParameterFilter { $Method -ne 'Get' }
    }

    It 'lists snapshots oldest first, without the current-state entry' {
        $snapshots = @(Get-ProxmoxVMSnapshot -VMId 101 -Connection $connection)

        $snapshots.Name | Should -Be @('clean', 'after-update')
        $snapshots[1].ParentSnapshotName | Should -Be 'clean'
        $snapshots[1].IncludesMemory | Should -BeTrue
        $snapshots[1].Notes | Should -Be 'Patched'
        $snapshots[1].CreationTime | Should -Be ([DateTimeOffset]::FromUnixTimeSeconds(1767000000).LocalDateTime)
    }

    It 'filters by name and reports an exact name that is not found' {
        (Get-ProxmoxVMSnapshot -VMId 101 -Connection $connection -Name 'after*').Name | Should -Be 'after-update'
        Get-ProxmoxVMSnapshot -VMId 101 -Connection $connection -Name 'missing' -ErrorVariable snapshotErrors -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        $snapshotErrors[0].Exception.Message | Should -Be "VM 101 has no snapshot named 'missing'."
    }

    It 'creates a snapshot with name, notes, and memory' {
        Checkpoint-ProxmoxVM -VMId 101 -Connection $connection -SnapshotName before-upgrade -Notes 'Before upgrade' -IncludeMemory | Should -Be 'UPID:pve01:snap'

        $requests[0].Path | Should -Be '/nodes/pve01/qemu/101/snapshot'
        $requests[0].Body.snapname | Should -Be 'before-upgrade'
        $requests[0].Body.description | Should -Be 'Before upgrade'
        $requests[0].Body.vmstate | Should -BeTrue
    }

    It 'generates a valid snapshot name when none is given' {
        Checkpoint-ProxmoxVM -VMId 101 -Connection $connection | Out-Null

        $requests[0].Body.snapname | Should -Match '^snap-\d{8}-\d{6}$'
    }

    It 'rejects snapshot names Proxmox does not allow' {
        { Checkpoint-ProxmoxVM -VMId 101 -Connection $connection -SnapshotName 'before upgrade' } | Should -Throw
        { Checkpoint-ProxmoxVM -VMId 101 -Connection $connection -SnapshotName '1st' } | Should -Throw
    }

    It 'waits and returns the snapshot with -PassThru' {
        $snapshot = Checkpoint-ProxmoxVM -VMId 101 -Connection $connection -SnapshotName clean -PassThru

        $snapshot.Name | Should -Be 'clean'
        Should -Invoke Wait-ProxmoxTaskInternal -ModuleName PSProxmox -Times 1 -Exactly
    }

    It 'rolls back, optionally starting the VM' {
        Restore-ProxmoxVMSnapshot -VMId 101 -Connection $connection -Name clean -Start -Confirm:$false | Out-Null

        $requests[0].Method | Should -Be 'Post'
        $requests[0].Path | Should -Be '/nodes/pve01/qemu/101/snapshot/clean/rollback'
        $requests[0].Body.start | Should -BeTrue
    }

    It 'removes every snapshot piped in' {
        Get-ProxmoxVMSnapshot -VMId 101 -Connection $connection | Remove-ProxmoxVMSnapshot -Connection $connection -Wait | Out-Null

        $requests.Method | Should -Be @('Delete', 'Delete')
        $requests.Path | Should -Be @('/nodes/pve01/qemu/101/snapshot/clean', '/nodes/pve01/qemu/101/snapshot/after-update')
    }
}
