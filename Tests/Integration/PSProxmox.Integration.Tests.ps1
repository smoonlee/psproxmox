BeforeDiscovery {
    $script:SkipIntegration = -not ($env:PSPROXMOX_TEST_SERVER -and $env:PSPROXMOX_TEST_CREDENTIAL)
    $script:SkipWrite = $env:PSPROXMOX_TEST_ALLOW_WRITE -ne 'true'
    $script:SkipAgent = -not $env:PSPROXMOX_TEST_AGENT_VMID
}

Describe 'PSProxmox live integration' -Tag 'Integration' -Skip:$SkipIntegration {
    BeforeAll {
        Import-Module "$PSScriptRoot/../../PSProxmox.psd1" -Force

        $connectParameters = @{
            Server = $env:PSPROXMOX_TEST_SERVER
            CredentialName = $env:PSPROXMOX_TEST_CREDENTIAL
            Name = 'integration'
            SkipCertificateCheck = $env:PSPROXMOX_TEST_SKIP_CERT_CHECK -ne 'false'
        }
        if ($env:PSPROXMOX_TEST_PORT) { $connectParameters.Port = [int] $env:PSPROXMOX_TEST_PORT }
        if ($env:PSPROXMOX_TEST_VAULT) { $connectParameters.Vault = $env:PSPROXMOX_TEST_VAULT }
        if ($env:PSPROXMOX_TEST_NODE) { $connectParameters.DefaultNode = $env:PSPROXMOX_TEST_NODE }

        $script:connection = Connect-ProxmoxServer @connectParameters
        $script:node = if ($env:PSPROXMOX_TEST_NODE) {
            $env:PSPROXMOX_TEST_NODE
        }
        else {
            @(Get-ProxmoxNode -Connection $script:connection)[0].node
        }
    }

    AfterAll {
        if ($script:connection) {
            Disconnect-ProxmoxServer -Connection $script:connection
        }
    }

    Context 'Read-only' {
        It 'lists nodes and finds the target node online' {
            $target = Get-ProxmoxNode -Connection $connection -Name $node
            $target | Should -Not -BeNullOrEmpty
            $target.Status | Should -Be 'Online'
            $target.LogicalProcessorCount | Should -BeGreaterThan 0
            $target.MemoryCapacity | Should -BeGreaterThan 0
        }

        It 'lists storage on the target node' {
            @(Get-ProxmoxStorage -Connection $connection -Node $node).Count |
                Should -BeGreaterThan 0 -Because 'Proxmox hides storage the token cannot audit; grant Datastore.Audit (e.g. PVEAuditor on /) or disable Privilege Separation'
        }

        It 'lists network bridges on the target node' {
            $bridges = @(Get-ProxmoxNetworkBridge -Connection $connection -Node $node)
            $bridges.Count | Should -BeGreaterThan 0 -Because 'the token needs Sys.Audit on the node (e.g. PVEAuditor on /) or Privilege Separation disabled'
            $bridges.iface | Should -Not -BeNullOrEmpty
        }

        It 'lists VMs as PSProxmox.VM objects' {
            $vms = @(Get-ProxmoxVM -Connection $connection -Node $node)
            if ($vms.Count -eq 0) {
                Set-ItResult -Skipped -Because "node '$node' has no VMs"
                return
            }

            foreach ($vm in $vms) {
                $vm.PSObject.TypeNames | Should -Contain 'PSProxmox.VM'
                $vm.ProcessorCount | Should -BeGreaterThan 0
                $vm.MemoryStartup | Should -BeGreaterThan 0
                $vm.Configuration | Should -Not -BeNullOrEmpty
            }
        }

        It 'lists recent tasks' {
            $tasks = @(Get-ProxmoxTask -Connection $connection -Node $node -Limit 5)
            $tasks.Count | Should -BeGreaterThan 0
            $tasks[0].PSObject.TypeNames | Should -Contain 'PSProxmox.Task'
            $tasks[0].Status | Should -BeIn 'Running', 'OK', 'Warning', 'Failed'
        }

        It 'lists the container template catalog' {
            $catalog = @(Get-ProxmoxContainerTemplate -Available -Connection $connection -Node $node)
            $catalog.Count | Should -BeGreaterThan 0
            $catalog[0].Name | Should -Match '\.tar\.(gz|xz|zst)$'
        }

        It 'lists users, API tokens, roles, and permissions' {
            $tokenId = (Get-ProxmoxCredential -Name $env:PSPROXMOX_TEST_CREDENTIAL -ErrorAction SilentlyContinue).Name
            (Get-ProxmoxUser -Connection $connection).UserId | Should -Contain 'root@pam'
            (Get-ProxmoxRole -Connection $connection).Name | Should -Contain 'PVEAuditor'
            @(Get-ProxmoxPermission -Connection $connection).Count | Should -BeGreaterThan 0
            { Get-ProxmoxApiToken -Connection $connection } | Should -Not -Throw
        }

        It 'lists backup jobs and groups, and builds console URLs' {
            { Get-ProxmoxBackupJob -Connection $connection } | Should -Not -Throw
            { Get-ProxmoxGroup -Connection $connection } | Should -Not -Throw
            Connect-ProxmoxVM -VMId 100 -Node $node -Connection $connection -PassThru -WhatIf | Should -Match "^https://.+:\d+/\?console=kvm&vmid=100&.*node=$node"
        }

        It 'allocates a free VMID from the cluster' {
            InModuleScope PSProxmox -Parameters @{ Connection = $connection } {
                param($Connection)
                $vmId = Get-ProxmoxNextVMId -Connection $Connection
                $vmId | Should -BeGreaterOrEqual 100
                Test-ProxmoxVMIdAvailable -Connection $Connection -VMId $vmId | Should -BeTrue
            }
        }
    }

    # Creates a small diskless VM, changes it, then deletes it.
    Context 'VM create, configure, and remove' -Skip:$SkipWrite {
        BeforeAll {
            $script:vmName = 'psproxmox-it-{0}' -f ([guid]::NewGuid().ToString('N').Substring(0, 8))
            $script:writeStartedAt = (Get-Date).AddMinutes(-1)
            $bridge = @(Get-ProxmoxNetworkBridge -Connection $connection -Node $node)[0].iface
            $script:created = New-ProxmoxVM -Connection $connection -Node $node -Name $vmName `
                -ProcessorCount 1 -MemoryStartupBytes 512MB -SwitchName $bridge -Notes 'PSProxmox integration test' -Tag psproxmox-test -Wait
        }

        AfterAll {
            if ($script:created) {
                $state = (Get-ProxmoxVM -Connection $connection -VMId $script:created.VMId -ErrorAction SilentlyContinue).State
                if ($state -and $state -ne 'Stopped') {
                    Stop-ProxmoxVM -Connection $connection -Node $node -VMId $script:created.VMId -Wait | Out-Null
                }
                Remove-ProxmoxVM -Connection $connection -Node $node -VMId $script:created.VMId -Confirm:$false -Wait | Out-Null
            }
        }

        It 'creates the VM with the requested settings' {
            $vm = $created | Get-ProxmoxVM

            $vm.Name | Should -Be $vmName
            $vm.State | Should -Be 'Stopped'
            $vm.ProcessorCount | Should -Be 1
            $vm.MemoryStartup | Should -Be 512MB
            $vm.DynamicMemoryEnabled | Should -BeFalse
            $vm.Notes | Should -Be 'PSProxmox integration test'
            $vm.Tags | Should -Contain 'psproxmox-test'
            $vm.NetworkAdapters.Count | Should -Be 1
        }

        It 'finds the VM by name' {
            (Get-ProxmoxVM -Connection $connection -Name $vmName).VMId | Should -Be $created.VMId
        }

        It 'changes CPU, memory, name, notes, and start action' {
            $vm = $created | Set-ProxmoxVM -ProcessorCount 2 -MemoryStartupBytes 1GB -DynamicMemory -MemoryMinimumBytes 512MB `
                -NewVMName "$vmName-renamed" -Notes 'Changed' -AutomaticStartAction Start -PassThru

            $vm.Name | Should -Be "$vmName-renamed"
            $vm.ProcessorCount | Should -Be 2
            $vm.MemoryStartup | Should -Be 1GB
            $vm.MemoryMinimum | Should -Be 512MB
            $vm.DynamicMemoryEnabled | Should -BeTrue
            $vm.Notes | Should -Be 'Changed'
            $vm.AutomaticStartAction | Should -Be 'Start'
        }

        It 'clears dynamic memory, notes, and tags' {
            $vm = $created | Set-ProxmoxVM -StaticMemory -Notes '' -Tag @() -AutomaticStartAction Nothing -PassThru

            $vm.DynamicMemoryEnabled | Should -BeFalse
            $vm.Notes | Should -BeNullOrEmpty
            $vm.Tags.Count | Should -Be 0
            $vm.AutomaticStartAction | Should -Be 'Nothing'
        }

        It 'adds and grows a hard disk' {
            # Prefer storage that supports snapshots: thin LVM, ZFS, Ceph, or file storage with qcow2 disks.
            $candidates = @(Get-ProxmoxStorage -Connection $connection -Node $node -Content images | Where-Object { "$($_.active)" -eq '1' })
            $candidates | Should -Not -BeNullOrEmpty -Because 'the node needs an active storage that can hold VM disks'
            $storage = @($candidates | Sort-Object { if ($_.type -in 'lvmthin', 'zfspool', 'rbd', 'dir', 'nfs', 'cifs') { 0 } else { 1 } })[0]
            $script:snapshotStorage = $storage.type -in 'lvmthin', 'zfspool', 'rbd', 'dir', 'nfs', 'cifs'
            $diskParameters = @{ Storage = $storage.storage; SizeBytes = 1GB }
            if ($storage.type -in 'dir', 'nfs', 'cifs') { $diskParameters.Format = 'Qcow2' }

            $disk = $created | Add-ProxmoxVMHardDiskDrive @diskParameters -PassThru
            $disk.Name | Should -Be 'scsi0'
            $disk.SizeBytes | Should -Be 1GB

            $disk | Resize-ProxmoxVMHardDiskDrive -SizeBytes 2GB -Wait | Out-Null
            ($created | Get-ProxmoxVMHardDiskDrive).SizeBytes | Should -Be 2GB
            ($created | Get-ProxmoxVM).HardDrives.Count | Should -Be 1
        }

        It 'adds, changes, and removes a DVD drive' {
            $drive = $created | Add-ProxmoxVMDvdDrive -PassThru
            $drive.DvdMediaType | Should -Be 'None'

            $iso = @(Get-ProxmoxStorage -Connection $connection -Node $node -Content iso |
                ForEach-Object { Get-ProxmoxISO -Connection $connection -Node $node -Storage $_.storage })[0]
            if ($iso) {
                ($drive | Set-ProxmoxVMDvdDrive -Path $iso.volid -PassThru).Path | Should -Be $iso.volid
                ($drive | Set-ProxmoxVMDvdDrive -Path $null -PassThru).DvdMediaType | Should -Be 'None'
            }

            $drive | Remove-ProxmoxVMDvdDrive -Confirm:$false
            @($created | Get-ProxmoxVMDvdDrive).Count | Should -Be 0
        }

        It 'creates, restores, and removes a snapshot' {
            if (-not $script:snapshotStorage) {
                Set-ItResult -Skipped -Because "node '$node' has no storage that supports snapshots"
                return
            }

            # Snapshots capture hardware settings (not the VM's notes), so check the CPU count.
            $created | Set-ProxmoxVM -ProcessorCount 1
            $snapshot = $created | Checkpoint-ProxmoxVM -SnapshotName psproxmox-it -Notes 'Integration test' -PassThru
            try {
                $snapshot.Name | Should -Be 'psproxmox-it'
                $snapshot.Notes | Should -Be 'Integration test'

                $created | Set-ProxmoxVM -ProcessorCount 2
                $snapshot | Restore-ProxmoxVMSnapshot -Confirm:$false -Wait | Out-Null
                ($created | Get-ProxmoxVM).ProcessorCount | Should -Be 1
            }
            finally {
                $snapshot | Remove-ProxmoxVMSnapshot -Wait | Out-Null
            }
            @($created | Get-ProxmoxVMSnapshot).Count | Should -Be 0
        }

        It 'moves the disk to another storage and back' {
            $disk = @($created | Get-ProxmoxVMHardDiskDrive)[0]
            $other = @(Get-ProxmoxStorage -Connection $connection -Node $node -Content images |
                Where-Object { "$($_.active)" -eq '1' -and $_.storage -ne $disk.Storage })[0]
            if (-not $other) {
                Set-ItResult -Skipped -Because "node '$node' has only one storage for VM disks"
                return
            }

            $created | Move-ProxmoxVMStorage -DestinationStorage $other.storage -Wait | Out-Null
            ($created | Get-ProxmoxVMHardDiskDrive).Storage | Should -Be $other.storage

            $created | Move-ProxmoxVMStorage -DestinationStorage $disk.Storage -Wait | Out-Null
            ($created | Get-ProxmoxVMHardDiskDrive).Storage | Should -Be $disk.Storage
        }

        It 'sets and clears cloud-init settings' {
            $created | Set-ProxmoxVM -CloudInitUser psproxmox -IPAddress 10.99.0.10/24 -Gateway 10.99.0.1 -NameServer 1.1.1.1 -SearchDomain lab.test `
                -SshPublicKey 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGy2lH1j5xQ3l3dZpV3n1pZ7mE0t5r6O1x5B2YlqvUe1 psproxmox@test'
            $config = ($created | Get-ProxmoxVM).Configuration
            $config.ciuser | Should -Be 'psproxmox'
            $config.ipconfig0 | Should -Be 'ip=10.99.0.10/24,gw=10.99.0.1'
            [uri]::UnescapeDataString($config.sshkeys).Trim() | Should -Be 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGy2lH1j5xQ3l3dZpV3n1pZ7mE0t5r6O1x5B2YlqvUe1 psproxmox@test'

            $created | Set-ProxmoxVM -CloudInitUser '' -IPAddress '' -NameServer @() -SearchDomain '' -SshPublicKey @()
            $config = ($created | Get-ProxmoxVM).Configuration
            foreach ($key in 'ciuser', 'ipconfig0', 'nameserver', 'searchdomain', 'sshkeys') {
                $config.PSObject.Properties[$key] | Should -BeNullOrEmpty -Because "$key should be cleared"
            }
        }

        It 'changes CPU type, boot order, firmware, and machine type' {
            $disk = @($created | Get-ProxmoxVMHardDiskDrive)[0]
            $vm = $created | Set-ProxmoxVM -CpuType host -BootOrder $disk.Name, net0 -Firmware OVMF -Storage $disk.Storage -Machine q35 -PassThru
            $vm.Firmware | Should -Be 'OVMF'
            $vm.Machine | Should -Be 'q35'
            $vm.Configuration.cpu | Should -Be 'host'
            $vm.Configuration.boot | Should -Be "order=$($disk.Name);net0"
            $vm.Configuration.efidisk0 | Should -Not -BeNullOrEmpty

            $created | Set-ProxmoxVM -Firmware SeaBIOS -Machine '' -BootOrder @() | Out-Null
            ($created | Get-ProxmoxVM).Firmware | Should -Be 'SeaBIOS'
        }

        It 'measures the VM''s usage history' {
            $measurement = $created | Measure-ProxmoxVM
            $measurement.GuestType | Should -Be 'VM'
            $measurement.Samples.Count | Should -BeGreaterThan 0
        }

        It 'lists the tasks run for the VM' {
            # VM IDs are reused, so only look at tasks since this test VM was created.
            $tasks = @(Get-ProxmoxTask -Connection $connection -Node $node -VMId $created.VMId -Since $writeStartedAt -Limit 100)
            $tasks.Type | Should -Contain 'qmcreate'
            ($tasks | Where-Object Type -EQ 'qmcreate').Status | Should -Be 'OK'
        }

        It 'starts, pauses, resumes, and stops the VM' {
            $created | Start-ProxmoxVM -Wait | Out-Null
            ($created | Get-ProxmoxVM).State | Should -Be 'Running'

            $created | Suspend-ProxmoxVM -Wait | Out-Null
            ($created | Get-ProxmoxVM).State | Should -Be 'Paused'

            $created | Resume-ProxmoxVM -Wait | Out-Null
            ($created | Get-ProxmoxVM).State | Should -Be 'Running'

            $created | Stop-ProxmoxVM -Wait | Out-Null
            ($created | Get-ProxmoxVM).State | Should -Be 'Stopped'
        }

        It 'backs up the VM and restores the backup as a new VM' {
            $backupStorage = @(Get-ProxmoxStorage -Connection $connection -Node $node -Content backup | Where-Object { "$($_.active)" -eq '1' })[0]
            if (-not $backupStorage) {
                Set-ItResult -Skipped -Because "node '$node' has no storage for backups"
                return
            }

            $backup = $created | Backup-ProxmoxVM -Storage $backupStorage.storage -Mode Stop -Notes 'psproxmox integration test' -PassThru
            try {
                $backup.VMId | Should -Be $created.VMId
                $backup.GuestType | Should -Be 'VM'
                ($created | Get-ProxmoxBackup -Storage $backupStorage.storage).VolumeId | Should -Contain $backup.VolumeId

                $restoredId = InModuleScope PSProxmox -Parameters @{ Connection = $connection } { param($Connection) Get-ProxmoxNextVMId -Connection $Connection }
                $backup | Restore-ProxmoxBackup -VMId $restoredId -Unique -Confirm:$false -Wait | Out-Null
                try {
                    $restored = Get-ProxmoxVM -VMId $restoredId -Connection $connection
                    $restored.HardDrives.Count | Should -Be 1
                    $restored.ProcessorCount | Should -Be ($created | Get-ProxmoxVM).ProcessorCount
                }
                finally {
                    Remove-ProxmoxVM -VMId $restoredId -Node $node -Connection $connection -Confirm:$false -Wait | Out-Null
                }
            }
            finally {
                $backup | Remove-ProxmoxBackup -Confirm:$false
            }
            ($created | Get-ProxmoxBackup -Storage $backupStorage.storage).VolumeId | Should -Not -Contain $backup.VolumeId
        }

        It 'removes and deletes the hard disk' {
            $created | Get-ProxmoxVMHardDiskDrive | Remove-ProxmoxVMHardDiskDrive -DeleteDisk -Confirm:$false

            @($created | Get-ProxmoxVMHardDiskDrive).Count | Should -Be 0
            ($created | Get-ProxmoxVM).Configuration.PSObject.Properties.Name | Should -Not -Match '^unused\d+$'
        }

        It 'converts the VM to a template' {
            $created | ConvertTo-ProxmoxVMTemplate -Confirm:$false -Wait | Out-Null
            ($created | Get-ProxmoxVM).IsTemplate | Should -BeTrue
        }
    }

    # Creates a small container from a template already on the node, then deletes it.
    Context 'Container create, configure, and remove' -Skip:$SkipWrite {
        BeforeAll {
            $script:ctTemplate = @(Get-ProxmoxContainerTemplate -Connection $connection -Node $node)[0]
            $script:ctStorage = @(Get-ProxmoxStorage -Connection $connection -Node $node -Content rootdir | Where-Object { "$($_.active)" -eq '1' })[0]
            $script:ctCreated = $null
            if ($ctTemplate -and $ctStorage) {
                $bridge = @(Get-ProxmoxNetworkBridge -Connection $connection -Node $node)[0].iface
                $script:ctCreated = New-ProxmoxContainer -Connection $connection -Node $node -Name ('psproxmox-ct-{0}' -f ([guid]::NewGuid().ToString('N').Substring(0, 6))) `
                    -Template $ctTemplate.VolumeId -Storage $ctStorage.storage -DiskSizeBytes 2GB -MemoryStartupBytes 256MB -SwitchName $bridge -Wait
            }
        }

        AfterAll {
            if ($script:ctCreated) {
                $state = (Get-ProxmoxContainer -Connection $connection -VMId $script:ctCreated.VMId -ErrorAction SilentlyContinue).State
                if ($state -and $state -ne 'Stopped') {
                    Stop-ProxmoxContainer -Connection $connection -Node $node -VMId $script:ctCreated.VMId -Wait | Out-Null
                }
                Remove-ProxmoxContainer -Connection $connection -Node $node -VMId $script:ctCreated.VMId -Confirm:$false -Wait | Out-Null
            }
        }

        It 'creates, changes, starts, and stops a container' {
            if (-not $ctCreated) {
                Set-ItResult -Skipped -Because "node '$node' has no container template; download one with Save-ProxmoxContainerTemplate"
                return
            }

            $ct = $ctCreated | Get-ProxmoxContainer
            $ct.State | Should -Be 'Stopped'
            $ct.Unprivileged | Should -BeTrue
            $ct.MemoryStartup | Should -Be 256MB

            ($ctCreated | Set-ProxmoxContainer -ProcessorCount 2 -Notes 'Integration test' -PassThru).ProcessorCount | Should -Be 2

            $ctCreated | Start-ProxmoxContainer -Wait | Out-Null
            ($ctCreated | Get-ProxmoxContainer).State | Should -Be 'Running'
            $ctCreated | Stop-ProxmoxContainer -Wait | Out-Null
            ($ctCreated | Get-ProxmoxContainer).State | Should -Be 'Stopped'
        }
    }

    # Runs a harmless, read-only command inside an existing VM with the QEMU guest agent: set PSPROXMOX_TEST_AGENT_VMID.
    Context 'Guest agent' -Skip:$SkipAgent {
        It 'reads guest information and runs a command in the guest' {
            $vmId = [int] $env:PSPROXMOX_TEST_AGENT_VMID
            $info = Get-ProxmoxVMGuestInfo -VMId $vmId -Node $node -Connection $connection
            $info.OperatingSystem | Should -Not -BeNullOrEmpty

            $command = if ($info.OperatingSystem -like '*Windows*') { @('cmd.exe', '/c', 'hostname') } else { @('hostname') }
            $result = Invoke-ProxmoxVMGuestCommand -VMId $vmId -Node $node -Connection $connection -Command $command
            $result.ExitCode | Should -Be 0
            $result.Output.Trim() | Should -Not -BeNullOrEmpty
        }
    }
}