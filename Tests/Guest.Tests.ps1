BeforeAll {
    Import-Module "$PSScriptRoot/../PSProxmox.psd1" -Force

    $script:connection = [pscustomobject]@{
        PSTypeName = 'PSProxmox.Connection'
        Id = 'test'
        Server = '172.18.131.146'
        Port = 8006
        DefaultNode = 'pve01'
    }
}

Describe 'Invoke-ProxmoxVMGuestCommand' {
    It 'starts the program through the agent as a JSON argument list and waits for its result' {
        $script:polls = 0
        Mock Start-Sleep -ModuleName PSProxmox {}
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { [pscustomobject]@{ pid = 4242 } } -ParameterFilter { $Path -like '*/agent/exec' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            $script:polls++
            if ($script:polls -lt 2) { [pscustomobject]@{ exited = 0 } }
            else { [pscustomobject]@{ exited = 1; exitcode = 3; 'out-data' = "out`n"; 'err-data' = "err`n"; 'out-truncated' = 0 } }
        } -ParameterFilter { $Path -like '*/agent/exec-status' }

        $result = Invoke-ProxmoxVMGuestCommand -VMId 100 -Command sh, -c, 'echo out' -InputData 'stdin' -Connection $connection

        $result.ExitCode | Should -Be 3
        $result.Output | Should -Be "out`n"
        $result.Error | Should -Be "err`n"
        $result.Truncated | Should -BeFalse
        $result.Command | Should -Be 'sh -c echo out'
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Post' -and $Path -eq '/nodes/pve01/qemu/100/agent/exec' -and
            ($JsonBody.command -join '|') -eq 'sh|-c|echo out' -and $JsonBody['input-data'] -eq 'stdin'
        }
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 2 -Exactly -ParameterFilter { $Query.pid -eq 4242 }
    }

    It 'throws with the guest process ID when the command outlives the timeout' {
        Mock Start-Sleep -ModuleName PSProxmox {}
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { [pscustomobject]@{ pid = 7 } } -ParameterFilter { $Path -like '*/agent/exec' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { [pscustomobject]@{ exited = 0 } } -ParameterFilter { $Path -like '*/agent/exec-status' }

        { Invoke-ProxmoxVMGuestCommand -VMId 100 -Command sleep, 999 -TimeoutSeconds 1 -Connection $connection } | Should -Throw '*still running*process ID 7*'
    }

    It 'runs nothing with -WhatIf' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}

        Invoke-ProxmoxVMGuestCommand -VMId 100 -Command reboot -Connection $connection -WhatIf

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 0 -Exactly
    }
}

Describe 'Get-ProxmoxVMGuestInfo' {
    It 'combines OS, host name, agent, file system, and user information' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            switch -Wildcard ($Path) {
                '*/get-osinfo' { [pscustomobject]@{ result = [pscustomobject]@{ 'pretty-name' = 'Ubuntu 26.04.1 LTS'; 'version-id' = '26.04'; 'kernel-release' = '7.0.0-56-generic'; machine = 'x86_64' } } }
                '*/get-host-name' { [pscustomobject]@{ result = [pscustomobject]@{ 'host-name' = 'vm-ubuntu' } } }
                '*/info' { [pscustomobject]@{ result = [pscustomobject]@{ version = '10.2.1' } } }
                '*/get-fsinfo' { [pscustomobject]@{ result = @([pscustomobject]@{ mountpoint = '/'; type = 'ext4'; 'total-bytes' = 100GB; 'used-bytes' = 40GB }) } }
                '*/get-users' { throw 'unsupported' }
            }
        }

        $info = Get-ProxmoxVMGuestInfo -VMId 100 -Connection $connection

        $info.HostName | Should -Be 'vm-ubuntu'
        $info.OperatingSystem | Should -Be 'Ubuntu 26.04.1 LTS'
        $info.KernelRelease | Should -Be '7.0.0-56-generic'
        $info.AgentVersion | Should -Be '10.2.1'
        $info.FileSystems[0].FreeBytes | Should -Be 60GB
        $info.Users.Count | Should -Be 0
    }

    It 'writes an error when the guest agent is not available' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { throw 'QEMU guest agent is not running' }

        Get-ProxmoxVMGuestInfo -VMId 100 -Connection $connection -ErrorVariable agentErrors -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        $reported = $agentErrors | Where-Object { $_.FullyQualifiedErrorId -like 'GuestAgentUnavailable*' }
        $reported.Exception.Message | Should -Match 'guest agent installed and enabled'
    }
}

Describe 'Console commands' {
    BeforeEach {
        Mock Start-Process -ModuleName PSProxmox {}
    }

    It '<Command> opens the <Viewer> console URL in the browser' -ForEach @(
        @{ Command = 'Connect-ProxmoxVM'; Viewer = 'noVNC'; Expected = 'https://172.18.131.146:8006/?console=kvm&vmid=100&vmname=web%2001&node=pve01&resize=off&cmd=&novnc=1' }
        @{ Command = 'Connect-ProxmoxContainer'; Viewer = 'xterm.js'; Expected = 'https://172.18.131.146:8006/?console=lxc&vmid=100&vmname=web%2001&node=pve01&resize=off&cmd=&xtermjs=1' }
    ) {
        & $Command -VMId 100 -Name 'web 01' -Connection $connection -PassThru | Should -Be $Expected

        Should -Invoke Start-Process -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $FilePath -eq $Expected }
    }

    It 'returns the URL without opening a browser with -WhatIf' {
        Connect-ProxmoxVM -VMId 100 -Connection $connection -PassThru -WhatIf | Should -BeLike 'https://*console=kvm*'

        Should -Invoke Start-Process -ModuleName PSProxmox -Times 0 -Exactly
    }
}

Describe 'Measure commands' {
    It 'summarizes usage history, turning per-second rates into totals' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @(
                [pscustomobject]@{ time = 1767000060; cpu = 0.5; mem = 2GB; netin = 100; netout = 10; diskread = 1000; diskwrite = 2000 }
                [pscustomobject]@{ time = 1767000000; cpu = 0.1; mem = 1GB; netin = 300; netout = 30; diskread = 0; diskwrite = 0 }
                [pscustomobject]@{ time = 1767000120 }
            )
        }

        $measurement = Measure-ProxmoxVM -VMId 100 -Timeframe Day -Consolidation Maximum -Connection $connection

        $measurement.GuestType | Should -Be 'VM'
        $measurement.Samples.Count | Should -Be 3
        $measurement.StartTime | Should -Be ([DateTimeOffset]::FromUnixTimeSeconds(1767000000).LocalDateTime)
        $measurement.AverageCPUUsage | Should -Be 30
        $measurement.MaximumCPUUsage | Should -Be 50
        $measurement.AverageMemoryUsed | Should -Be 1.5GB
        $measurement.MaximumMemoryUsed | Should -Be 2GB
        $measurement.NetworkInBytes | Should -Be 24000
        $measurement.DiskWriteBytes | Should -Be 120000
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Path -eq '/nodes/pve01/qemu/100/rrddata' -and $Query.timeframe -eq 'day' -and $Query.cf -eq 'MAX'
        }
    }

    It 'measures containers through the lxc endpoint' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { @() }

        (Measure-ProxmoxContainer -VMId 200 -Connection $connection).GuestType | Should -Be 'Container'

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -ParameterFilter { $Path -eq '/nodes/pve01/lxc/200/rrddata' -and $Query.cf -eq 'AVERAGE' }
    }
}

Describe 'Backup jobs' {
    It 'lists jobs with their selection, schedule, and retention' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @([pscustomobject]@{ id = 'backup-1'; enabled = 1; schedule = 'daily'; storage = 'local'; vmid = '101,102'; mode = 'snapshot'; compress = 'zstd'; 'prune-backups' = 'keep-last=3,keep-weekly=2'; 'next-run' = 1767000000; comment = 'Nightly' })
        }

        $job = Get-ProxmoxBackupJob -Connection $connection

        $job.Id | Should -Be 'backup-1'
        $job.VMIds | Should -Be @(101, 102)
        $job.AllGuests | Should -BeFalse
        $job.Mode | Should -Be 'Snapshot'
        $job.Compression | Should -Be 'Zstd'
        $job.KeepLast | Should -Be 3
        $job.KeepWeekly | Should -Be 2
        $job.NextRun | Should -Be ([DateTimeOffset]::FromUnixTimeSeconds(1767000000).LocalDateTime)
    }

    It 'creates a job for all guests except some, with retention' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}

        New-ProxmoxBackupJob -Schedule 'sun 01:00' -Storage local -All -ExcludeVMId 100, 101 -Mode Stop -KeepLast 3 -KeepDaily 7 -Id weekly -Connection $connection

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Post' -and $Path -eq '/cluster/backup' -and $Body.id -eq 'weekly' -and $Body.type -eq 'vzdump' -and
            $Body.schedule -eq 'sun 01:00' -and $Body.all -eq $true -and $Body.exclude -eq '100,101' -and $Body.mode -eq 'stop' -and
            $Body['prune-backups'] -eq 'keep-last=3,keep-daily=7' -and $Body.enabled -eq $true -and -not $Body.ContainsKey('vmid')
        }
    }

    It 'changes only the given settings and switches the selection cleanly' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}

        [pscustomobject]@{ Id = 'weekly' } | Set-ProxmoxBackupJob -Enabled $false -VMId 101 -Notes '' -Connection $connection

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Put' -and $Path -eq '/cluster/backup/weekly' -and $Body.enabled -eq $false -and $Body.vmid -eq '101' -and
            ($Body.delete -split ',' | Sort-Object) -join ',' -eq 'all,notes-template' -and -not $Body.ContainsKey('schedule')
        }
    }

    It 'removes a job' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {}

        Remove-ProxmoxBackupJob weekly -Connection $connection -Confirm:$false

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Method -eq 'Delete' -and $Path -eq '/cluster/backup/weekly' }
    }

    It 'shows the prune plan with -WhatIf and removes nothing' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @(
                [pscustomobject]@{ volid = 'local:backup/vzdump-qemu-101-new.vma.zst'; vmid = 101; ctime = 1767000200; mark = 'keep' }
                [pscustomobject]@{ volid = 'local:backup/vzdump-qemu-101-old.vma.zst'; vmid = 101; ctime = 1767000100; mark = 'remove' }
                [pscustomobject]@{ volid = 'local:backup/vzdump-qemu-101-pinned.vma.zst'; vmid = 101; ctime = 1767000000; mark = 'protected' }
            )
        } -ParameterFilter { $Method -eq 'Get' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {} -ParameterFilter { $Method -eq 'Delete' }

        $plan = @(Invoke-ProxmoxBackupPrune -Storage local -VMId 101 -GuestType VM -KeepLast 1 -Connection $connection -WhatIf)

        $plan.Action | Should -Be @('Keep', 'Remove', 'Protected')
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 0 -Exactly -ParameterFilter { $Method -eq 'Delete' }
        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Path -eq '/nodes/pve01/storage/local/prunebackups' -and $Query['prune-backups'] -eq 'keep-last=1' -and $Query.vmid -eq 101 -and $Query.type -eq 'qemu'
        }
    }

    It 'prunes with the same rules it planned with' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { @([pscustomobject]@{ volid = 'local:backup/old'; mark = 'remove'; ctime = 1 }) } -ParameterFilter { $Method -eq 'Get' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {} -ParameterFilter { $Method -eq 'Delete' }

        Invoke-ProxmoxBackupPrune -Storage local -KeepDaily 7 -Connection $connection -Confirm:$false

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $Method -eq 'Delete' -and $Query['prune-backups'] -eq 'keep-daily=7' }
    }
}

Describe 'Send-ProxmoxISO' {
    BeforeAll {
        $script:isoPath = Join-Path $TestDrive 'tools.iso'
        Set-Content -Path $isoPath -Value 'iso'
    }

    It 'uploads the file as multipart form data with the content type first' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { 'UPID:pve01:upload' }

        Send-ProxmoxISO -Path $isoPath -Storage local -Checksum abc -Connection $connection | Should -Be 'UPID:pve01:upload'

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter {
            $Method -eq 'Post' -and $Path -eq '/nodes/pve01/storage/local/upload' -and
            (@($Form.Keys) -join ',') -eq 'content,checksum,checksum-algorithm,filename' -and
            $Form.content -eq 'iso' -and $Form.checksum -eq 'abc' -and $Form.filename.Name -eq 'tools.iso'
        }
    }

    It 'accepts files from Get-ChildItem' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { 'UPID:pve01:upload' }

        Get-Item $isoPath | Send-ProxmoxISO -Connection $connection | Out-Null

        Should -Invoke Invoke-ProxmoxApiRequest -ModuleName PSProxmox -Times 1 -Exactly
    }

    It 'rejects files that are not ISO images' {
        $other = Join-Path $TestDrive 'notes.txt'
        Set-Content -Path $other -Value 'x'

        { Send-ProxmoxISO -Path $other -Connection $connection } | Should -Throw '*must end in .iso*'
    }
}
