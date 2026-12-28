BeforeAll {
    Import-Module "$PSScriptRoot/../PSProxmox.psd1" -Force

    $script:connection = [pscustomobject]@{
        PSTypeName = 'PSProxmox.Connection'
        Id = 'test'
        Server = '172.18.131.146'
        Port = 8006
        DefaultNode = 'pve01'
        SkipCertificateCheck = $true
    }
}

Describe 'Task history' {
    It 'lists tasks with filters as PSProxmox.Task objects' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @(
                [pscustomobject]@{ upid = 'UPID:pve01:1:qmstart:101:root@pam:'; node = 'pve01'; type = 'qmstart'; id = '101'; user = 'root@pam'; status = 'OK'; starttime = 1767000000; endtime = 1767000005 }
                [pscustomobject]@{ upid = 'UPID:pve01:2:vzdump:101:root@pam:'; node = 'pve01'; type = 'vzdump'; id = '101'; user = 'root@pam'; status = 'WARNINGS: 1'; starttime = 1767000100; endtime = 1767000200 }
                [pscustomobject]@{ upid = 'UPID:pve01:3:qmstart:102:root@pam:'; node = 'pve01'; type = 'qmstart'; id = '102'; user = 'root@pam'; status = 'start failed: timeout'; starttime = 1767000300; endtime = 1767000400 }
                [pscustomobject]@{ upid = 'UPID:pve01:4:vncproxy::root@pam:'; node = 'pve01'; type = 'vncproxy'; id = ''; user = 'root@pam'; starttime = 1767000500 }
            )
        } -ParameterFilter { $Path -eq '/nodes/pve01/tasks' }

        $tasks = @(Get-ProxmoxTask -Connection $connection -VMId 101 -Type qmstart -Failed -Running -Since ([DateTimeOffset]::FromUnixTimeSeconds(1767000000).LocalDateTime) -Limit 10)

        $tasks.Status | Should -Be @('OK', 'Warning', 'Failed', 'Running')
        $tasks[0].PSObject.TypeNames | Should -Contain 'PSProxmox.Task'
        $tasks[0].VMId | Should -Be 101
        $tasks[0].Duration | Should -Be ([timespan]::FromSeconds(5))
        $tasks[2].ExitStatus | Should -Be 'start failed: timeout'
        $tasks[3].VMId | Should -BeNullOrEmpty
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Query.vmid -eq 101 -and $Query.typefilter -eq 'qmstart' -and $Query.errors -eq 1 -and $Query.source -eq 'active' -and $Query.since -eq 1767000000 -and $Query.limit -eq 10
        }
    }

    It 'reads a single task from the node named in its UPID' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            [pscustomobject]@{ upid = 'UPID:pve02:9:qmstop:5:root@pam:'; node = 'pve02'; type = 'qmstop'; id = '5'; status = 'stopped'; exitstatus = 'OK'; starttime = 1767000000 }
        }

        $task = Get-ProxmoxTask -UPID 'UPID:pve02:9:qmstop:5:root@pam:' -Connection $connection

        $task.Status | Should -Be 'OK'
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -ParameterFilter { $Path -eq '/nodes/pve02/tasks/UPID:pve02:9:qmstop:5:root@pam:/status' }
    }

    It 'stops tasks piped from Get-ProxmoxTask' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}
        $running = [pscustomobject]@{ UPID = 'UPID:pve02:9:vzdump:5:root@pam:'; Node = 'pve02' }

        $running | Stop-ProxmoxTask -Connection $connection

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Method -eq 'Delete' -and $Path -eq '/nodes/pve02/tasks/UPID:pve02:9:vzdump:5:root@pam:' }
    }

    It 'treats a task that finishes with warnings as successful' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { [pscustomobject]@{ status = 'stopped'; exitstatus = 'WARNINGS: 2' } }

        $result = Wait-ProxmoxTask -UPID 'UPID:pve01:1:vzdump:101:root@pam:' -Connection $connection -WarningVariable warnings -WarningAction SilentlyContinue

        $result.exitstatus | Should -Be 'WARNINGS: 2'
        $warnings[0] | Should -BeLike '*warnings: 2*'
    }
}

Describe 'Move-ProxmoxVMStorage' {
    BeforeEach {
        $script:requests = [System.Collections.Generic.List[object]]::new()
        Mock Wait-ProxmoxTaskInternal -ModuleName PSProxmox { [pscustomobject]@{ exitstatus = 'OK' } }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            [pscustomobject]@{
                scsi0 = 'local-data:vm-100-disk-1,size=32G'
                scsi1 = 'local-lvm:vm-100-disk-2,size=8G'
                ide2 = 'local:iso/a.iso,media=cdrom'
                efidisk0 = 'local-data:vm-100-disk-0,efitype=4m,size=4M'
            }
        } -ParameterFilter { $Method -eq 'Get' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            $script:requests.Add([pscustomobject]@{ Path = $Path; Body = $Body })
            "UPID:pve01:move:$($Body.disk)"
        } -ParameterFilter { $Method -eq 'Post' }
    }

    It 'moves every disk that is not already on the destination, one at a time' {
        Move-ProxmoxVMStorage -VMId 100 -Connection $connection -DestinationStorage local-lvm | Out-Null

        $requests.Body.disk | Should -Be @('scsi0', 'efidisk0')
        $requests[0].Path | Should -Be '/nodes/pve01/qemu/100/move_disk'
        $requests[0].Body.storage | Should -Be 'local-lvm'
        $requests[0].Body.delete | Should -BeTrue
        Should -Invoke Wait-ProxmoxTaskInternal -ModuleName PSProxmox -Times 2 -Exactly
    }

    It 'moves one disk, keeping the source and converting the format' {
        Move-ProxmoxVMStorage -VMId 100 -Connection $connection -DestinationStorage local -ControllerLocation 1 -Format Qcow2 -KeepSource | Should -Be 'UPID:pve01:move:scsi1'

        $requests.Count | Should -Be 1
        $requests[0].Body.delete | Should -BeFalse
        $requests[0].Body.format | Should -Be 'qcow2'
    }

    It 'throws for a disk that does not exist' {
        { Move-ProxmoxVMStorage -VMId 100 -Connection $connection -DestinationStorage local -ControllerLocation 5 } | Should -Throw '*has no hard disk at scsi5*'
    }
}

Describe 'ConvertTo-ProxmoxVMTemplate' {
    It 'converts the VM and waits for the task' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { 'UPID:pve01:template' }
        Mock Wait-ProxmoxTaskInternal -ModuleName PSProxmox { [pscustomobject]@{ exitstatus = 'OK' } }

        (ConvertTo-ProxmoxVMTemplate -VMId 9000 -Connection $connection -Confirm:$false -Wait).exitstatus | Should -Be 'OK'

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Method -eq 'Post' -and $Path -eq '/nodes/pve01/qemu/9000/template' }
    }
}

Describe 'ISO download and removal' {
    It 'downloads an ISO named after the URL, with a checksum' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { 'UPID:pve01:download' }

        Save-ProxmoxISO -Uri 'https://example.test/images/virtio-win.iso' -Connection $connection -Checksum abc123 | Should -Be 'UPID:pve01:download'

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Path -eq '/nodes/pve01/storage/local/download-url' -and
            $Body.url -eq 'https://example.test/images/virtio-win.iso' -and
            $Body.filename -eq 'virtio-win.iso' -and
            $Body.content -eq 'iso' -and
            $Body.checksum -eq 'abc123' -and
            $Body['checksum-algorithm'] -eq 'sha256'
        }
    }

    It 'rejects a file name that is not an ISO image' {
        { Save-ProxmoxISO -Uri 'https://example.test/download?id=5' -Connection $connection } | Should -Throw '*must end in .iso*'
        { Save-ProxmoxISO -Uri 'ftp://example.test/a.iso' -Connection $connection } | Should -Throw '*http or https*'
    }

    It 'deletes ISOs piped from Get-ProxmoxISO' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}

        [pscustomobject]@{ volid = 'local:iso/old.iso' } | Remove-ProxmoxISO -Connection $connection -Confirm:$false

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Method -eq 'Delete' -and $Path -eq '/nodes/pve01/storage/local/content/local%3Aiso%2Fold.iso' }
    }
}

Describe 'Set-ProxmoxVM cloud-init settings' {
    BeforeEach {
        $script:requests = [System.Collections.Generic.List[object]]::new()
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { $script:requests.Add([pscustomobject]@{ Body = $Body }) }
    }

    It 'sets user, password, network, DNS, and encoded SSH keys' {
        $password = ConvertTo-SecureString 'P@ss' -AsPlainText -Force
        Set-ProxmoxVM -VMId 101 -Connection $connection -CloudInitUser admin -CloudInitPassword $password -IPAddress 10.0.0.5/24 -Gateway 10.0.0.1 `
            -NameServer 1.1.1.1, 8.8.8.8 -SearchDomain lab.test -SshPublicKey 'ssh-ed25519 AAAA a@b', 'ssh-rsa BBBB c@d'

        $body = $requests[0].Body
        $body.ciuser | Should -Be 'admin'
        $body.cipassword | Should -Be 'P@ss'
        $body.ipconfig0 | Should -Be 'ip=10.0.0.5/24,gw=10.0.0.1'
        $body.nameserver | Should -Be '1.1.1.1 8.8.8.8'
        $body.searchdomain | Should -Be 'lab.test'
        $body.sshkeys | Should -Be 'ssh-ed25519%20AAAA%20a%40b%0Assh-rsa%20BBBB%20c%40d'
    }

    It 'clears settings given empty values' {
        Set-ProxmoxVM -VMId 101 -Connection $connection -CloudInitUser '' -IPAddress '' -NameServer @() -SearchDomain '' -SshPublicKey @()

        $requests[0].Body.delete -split ',' | Sort-Object | Should -Be @('ciuser', 'ipconfig0', 'nameserver', 'searchdomain', 'sshkeys')
    }

    It 'requires -IPAddress with -Gateway' {
        { Set-ProxmoxVM -VMId 101 -Connection $connection -Gateway 10.0.0.1 } | Should -Throw '*-Gateway requires -IPAddress*'
    }
}

Describe 'Backups' {
    BeforeEach {
        Mock Wait-ProxmoxTaskInternal -ModuleName PSProxmox { [pscustomobject]@{ exitstatus = 'OK' } }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { @([pscustomobject]@{ storage = 'local'; active = 1 }, [pscustomobject]@{ storage = 'nfs'; active = 0 }) } -ParameterFilter { $Path -eq '/nodes/pve01/storage' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @(
                [pscustomobject]@{ volid = 'local:backup/vzdump-qemu-101-2026_12_28-10_00_00.vma.zst'; vmid = 101; format = 'vma.zst'; size = 104857600; ctime = 1766916000; notes = 'web01'; protected = 1 }
                [pscustomobject]@{ volid = 'local:backup/vzdump-lxc-200-2026_12_28-11_00_00.tar.zst'; vmid = 200; format = 'tar.zst'; size = 52428800; ctime = 1766919600 }
            )
        } -ParameterFilter { $Path -eq '/nodes/pve01/storage/local/content' }
    }

    It 'lists backups from active backup storage, newest first' {
        $backups = @(Get-ProxmoxBackup -Connection $connection)

        $backups.VMId | Should -Be @(200, 101)
        $backups[0].GuestType | Should -Be 'Container'
        $backups[1].GuestType | Should -Be 'VM'
        $backups[1].Protected | Should -BeTrue
        $backups[1].SizeBytes | Should -Be 100MB
        $backups[1].Storage | Should -Be 'local'
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 0 -Exactly -ParameterFilter { $Path -like '*/nfs/*' }
    }

    It 'starts a backup with mode, compression, notes, and protection' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { 'UPID:pve01:vzdump' } -ParameterFilter { $Path -eq '/nodes/pve01/vzdump' }

        Backup-ProxmoxVM -VMId 101 -Connection $connection -Storage local -Mode Stop -Compression None -Notes '{{guestname}}' -Protected | Should -Be 'UPID:pve01:vzdump'

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Path -eq '/nodes/pve01/vzdump' -and $Body.vmid -eq 101 -and $Body.storage -eq 'local' -and $Body.mode -eq 'stop' -and
            $Body.compress -eq '0' -and $Body['notes-template'] -eq '{{guestname}}' -and $Body.protected
        }
    }

    It 'restores a <Kind> backup through the <Endpoint> endpoint' -ForEach @(
        @{ Kind = 'VM'; VolumeId = 'local:backup/vzdump-qemu-101-2026_12_28-10_00_00.vma.zst'; Endpoint = '/nodes/pve01/qemu'; Key = 'archive' }
        @{ Kind = 'container'; VolumeId = 'local:backup/vzdump-lxc-200-2026_12_28-11_00_00.tar.zst'; Endpoint = '/nodes/pve01/lxc'; Key = 'ostemplate' }
    ) {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { 'UPID:pve01:restore' } -ParameterFilter { $Method -eq 'Post' }

        Restore-ProxmoxBackup -VolumeId $VolumeId -VMId 999 -Storage local-lvm -Unique -Connection $connection -Confirm:$false | Out-Null

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Path -eq $Endpoint -and $Body.vmid -eq 999 -and $Body[$Key] -eq $VolumeId -and $Body.storage -eq 'local-lvm' -and $Body.unique
        }
    }

    It 'restores to the original ID by default and overwrites only with -Force' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { 'UPID:pve01:restore' } -ParameterFilter { $Method -eq 'Post' }

        Restore-ProxmoxBackup -VolumeId 'local:backup/vzdump-qemu-101-2026_12_28-10_00_00.vma.zst' -Force -Connection $connection -Confirm:$false | Out-Null

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Body.vmid -eq 101 -and $Body.force }
    }

    It 'rejects volume IDs that are not backups' {
        { Restore-ProxmoxBackup -VolumeId 'local:iso/a.iso' -Connection $connection -Confirm:$false } | Should -Throw "*isn't a Proxmox backup*"
        { Remove-ProxmoxBackup -VolumeId 'local:iso/a.iso' -Connection $connection -Confirm:$false } | Should -Throw "*isn't a backup*"
    }

    It 'deletes backups piped from Get-ProxmoxBackup' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {} -ParameterFilter { $Method -eq 'Delete' }

        Get-ProxmoxBackup -Connection $connection -VMId 101 | Where-Object VMId -EQ 101 | Remove-ProxmoxBackup -Connection $connection -Confirm:$false

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Delete' -and $Path -eq '/nodes/pve01/storage/local/content/local%3Abackup%2Fvzdump-qemu-101-2026_12_28-10_00_00.vma.zst'
        }
    }
}
