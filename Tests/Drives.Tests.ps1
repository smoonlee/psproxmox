BeforeAll {
    Import-Module "$PSScriptRoot/../PSProxmox.psd1" -Force

    $script:connection = [pscustomobject]@{
        PSTypeName = 'PSProxmox.Connection'
        Id = 'test'
        DefaultNode = 'pve01'
    }

    $script:vmConfig = [pscustomobject]@{
        name = 'win01'
        scsi0 = 'local-lvm:vm-101-disk-1,discard=on,size=80G,ssd=1'
        virtio1 = 'ceph:vm-101-disk-2,size=512M'
        sata0 = 'local:101/vm-101-disk-3.qcow2,size=1T'
        ide2 = 'local:iso/win11.iso,media=cdrom,size=5G'
        ide0 = 'none,media=cdrom'
        ide3 = 'local-lvm:vm-101-cloudinit,media=cdrom'
        efidisk0 = 'local-lvm:vm-101-disk-0,efitype=4m,size=4M'
        net0 = 'virtio=BC:24:11:00:00:01,bridge=vmbr0'
    }
}

Describe 'DVD drive commands' {
    BeforeEach {
        $script:requests = [System.Collections.Generic.List[object]]::new()
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { $vmConfig } -ParameterFilter { $Method -eq 'Get' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            $script:requests.Add([pscustomobject]@{ Method = $Method; Path = $Path; Body = $Body })
        } -ParameterFilter { $Method -eq 'Put' }
    }

    It 'lists DVD drives but not the cloud-init drive' {
        $drives = @(Get-ProxmoxVMDvdDrive -VMId 101 -Connection $connection)

        $drives.Name | Should -Be @('ide0', 'ide2')
        $drives[0].DvdMediaType | Should -Be 'None'
        $drives[0].Path | Should -BeNullOrEmpty
        $drives[1].DvdMediaType | Should -Be 'ISO'
        $drives[1].Path | Should -Be 'local:iso/win11.iso'
        $drives[1].ControllerType | Should -Be 'IDE'
        $drives[1].ControllerLocation | Should -Be 2
    }

    It 'adds a drive in the first free slot of the controller' {
        Add-ProxmoxVMDvdDrive -VMId 101 -Connection $connection -Path 'local:iso/virtio-win.iso'

        $requests[0].Body.ide1 | Should -Be 'local:iso/virtio-win.iso,media=cdrom'
    }

    It 'adds an empty drive on a chosen controller and slot' {
        Add-ProxmoxVMDvdDrive -VMId 101 -Connection $connection -ControllerType SATA -ControllerLocation 3

        $requests[0].Body.sata3 | Should -Be 'none,media=cdrom'
    }

    It 'refuses to add a drive where a device already exists' {
        { Add-ProxmoxVMDvdDrive -VMId 101 -Connection $connection -ControllerType SCSI -ControllerLocation 0 } | Should -Throw '*already has a device at scsi0*'
        $requests.Count | Should -Be 0
    }

    It 'inserts and ejects media' {
        Set-ProxmoxVMDvdDrive -VMId 101 -Connection $connection -ControllerLocation 0 -Path 'local:iso/virtio-win.iso'
        Set-ProxmoxVMDvdDrive -VMId 101 -Connection $connection -ControllerLocation 2 -Path $null

        $requests[0].Body.ide0 | Should -Be 'local:iso/virtio-win.iso,media=cdrom'
        $requests[1].Body.ide2 | Should -Be 'none,media=cdrom'
    }

    It 'ejects media from every DVD drive piped in' {
        Get-ProxmoxVMDvdDrive -VMId 101 -Connection $connection | Set-ProxmoxVMDvdDrive -Connection $connection -Path $null

        $requests.Body.Keys | Should -Be @('ide0', 'ide2')
    }

    It '<Command> refuses to change a hard disk or the cloud-init drive' -ForEach @(
        @{ Command = 'Set-ProxmoxVMDvdDrive'; Type = 'SCSI'; Location = 0 }
        @{ Command = 'Remove-ProxmoxVMDvdDrive'; Type = 'IDE'; Location = 3 }
    ) {
        { & $Command -VMId 101 -Connection $connection -ControllerType $Type -ControllerLocation $Location -Confirm:$false } | Should -Throw '*has no DVD drive*'
        $requests.Count | Should -Be 0
    }

    It 'removes a DVD drive' {
        Remove-ProxmoxVMDvdDrive -VMId 101 -Connection $connection -ControllerLocation 0 -Confirm:$false

        $requests[0].Body.delete | Should -Be 'ide0'
    }
}

Describe 'Hard disk commands' {
    BeforeEach {
        $script:requests = [System.Collections.Generic.List[object]]::new()
        Mock Wait-ProxmoxTaskInternal -ModuleName PSProxmox { [pscustomobject]@{ exitstatus = 'OK' } }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { $vmConfig } -ParameterFilter { $Method -eq 'Get' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            $script:requests.Add([pscustomobject]@{ Method = $Method; Path = $Path; Body = $Body })
            if ($Path -like '*/resize') { 'UPID:pve01:resize' } else { 'UPID:pve01:config' }
        } -ParameterFilter { $Method -in 'Put', 'Post' }
    }

    It 'lists hard disks with sizes, but not DVD, cloud-init, or EFI drives' {
        $disks = @(Get-ProxmoxVMHardDiskDrive -VMId 101 -Connection $connection)

        $disks.Name | Should -Be @('sata0', 'scsi0', 'virtio1')
        $scsi = $disks | Where-Object Name -EQ scsi0
        $scsi.Storage | Should -Be 'local-lvm'
        $scsi.Path | Should -Be 'local-lvm:vm-101-disk-1'
        $scsi.SizeBytes | Should -Be 80GB
        $scsi.SSD | Should -BeTrue
        $scsi.Discard | Should -BeTrue
        ($disks | Where-Object Name -EQ virtio1).SizeBytes | Should -Be 512MB
        ($disks | Where-Object Name -EQ sata0).SizeBytes | Should -Be 1TB
        ($disks | Where-Object Name -EQ sata0).Format | Should -Be 'qcow2'
    }

    It 'adds a disk in the first free slot' {
        Add-ProxmoxVMHardDiskDrive -VMId 101 -Connection $connection -Storage local-lvm -SizeBytes 32GB -SSD

        $requests[0].Method | Should -Be 'Post'
        $requests[0].Path | Should -Be '/nodes/pve01/qemu/101/config'
        $requests[0].Body.scsi1 | Should -Be 'local-lvm:32,ssd=1'
        Should -Invoke Wait-ProxmoxTaskInternal -ModuleName PSProxmox -Times 1 -Exactly -ParameterFilter { $UPID -eq 'UPID:pve01:config' }
    }

    It 'rejects a disk size that is not whole gigabytes' {
        { Add-ProxmoxVMHardDiskDrive -VMId 101 -Connection $connection -Storage local-lvm -SizeBytes 1.5GB } | Should -Throw '*whole number of gigabytes*'
    }

    It 'grows a disk to an absolute size and waits for the task' {
        Mock Wait-ProxmoxTaskInternal -ModuleName PSProxmox { [pscustomobject]@{ exitstatus = 'OK' } }

        (Resize-ProxmoxVMHardDiskDrive -VMId 101 -Connection $connection -ControllerLocation 0 -SizeBytes 100GB -Wait).exitstatus | Should -Be 'OK'

        $requests[0].Path | Should -Be '/nodes/pve01/qemu/101/resize'
        $requests[0].Body.disk | Should -Be 'scsi0'
        $requests[0].Body.size | Should -Be '100G'
    }

    It 'refuses to shrink a disk' {
        { Resize-ProxmoxVMHardDiskDrive -VMId 101 -Connection $connection -ControllerLocation 0 -SizeBytes 40GB } | Should -Throw "*can't be shrunk*"
        $requests.Count | Should -Be 0
    }

    It 'refuses to resize a DVD drive' {
        { Resize-ProxmoxVMHardDiskDrive -VMId 101 -Connection $connection -ControllerType IDE -ControllerLocation 2 -SizeBytes 10GB } | Should -Throw '*has no hard disk at ide2*'
    }

    It 'detaches a disk, keeping the volume, by default' {
        Remove-ProxmoxVMHardDiskDrive -VMId 101 -Connection $connection -ControllerType VirtIO -ControllerLocation 1 -Confirm:$false

        $requests.Count | Should -Be 1
        $requests[0].Body.delete | Should -Be 'virtio1'
    }

    It 'deletes the detached volume with -DeleteDisk' {
        $script:getCalls = 0
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            $script:getCalls++
            if ($script:getCalls -eq 1) { $vmConfig }
            else { [pscustomobject]@{ unused0 = 'local-lvm:vm-101-disk-9'; unused1 = 'ceph:vm-101-disk-2' } }
        } -ParameterFilter { $Method -eq 'Get' }

        Remove-ProxmoxVMHardDiskDrive -VMId 101 -Connection $connection -ControllerType VirtIO -ControllerLocation 1 -DeleteDisk -Confirm:$false

        $requests.Body.delete | Should -Be @('virtio1', 'unused1')
    }
}

Describe 'VM objects include drives' {
    It 'adds HardDrives and DVDDrives to Get-ProxmoxVM output' {
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox {
            @([pscustomobject]@{ type = 'qemu'; vmid = 101; name = 'win01'; node = 'pve01'; status = 'stopped' })
        } -ParameterFilter { $Path -eq '/cluster/resources' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { $vmConfig } -ParameterFilter { $Path -like '*/config' }
        Mock Invoke-ProxmoxApiRequest -ModuleName PSProxmox { [pscustomobject]@{ status = 'stopped' } } -ParameterFilter { $Path -like '*/status/current' }

        $vm = Get-ProxmoxVM -VMId 101 -Connection $connection

        $vm.HardDrives.Name | Should -Be @('sata0', 'scsi0', 'virtio1')
        $vm.DVDDrives.Name | Should -Be @('ide0', 'ide2')
    }
}
