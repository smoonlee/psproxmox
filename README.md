# PSProxmox

![PSProxmox architecture: PowerShell scripts call PSProxmox cmdlets, which talk to the Proxmox VE REST API over HTTPS](docs/images/psproxmox-architecture.svg)

PSProxmox is a PowerShell 7 module for managing Proxmox VE from scripts and automation. The module uses PowerShell-native cmdlet names and object flow, with explicit `-Connection` support for multi-server environments and `-Node` for Proxmox node targeting.

PSProxmox 1.0 has 152 commands. VM management is modelled on Hyper-V's VM commands: creating, configuring, powering, migrating, and measuring VMs, their disks, DVD drives, network adapters, and snapshots, and running commands in them through the guest agent. It also covers LXC containers with the same depth, backups and backup jobs, ISOs and templates, the firewall, storage, node networking and power, cluster features (pools, high availability, replication, and SDN), task history, and users, groups, API tokens, and permissions. Every command has built-in help: `Get-Help <command> -Full`.

## Documentation

- [Command reference](docs/commands.md): every command, its parameters, and examples
- [Architecture](docs/architecture.md): connections, authentication, tasks, and how to add a command
- [Coming from Hyper-V](docs/hyper-v.md): how `Get-VM`, `New-VM`, and `Set-VM` map to PSProxmox
- [QEMU guest agent](docs/guest-agent.md): installing the agent on Linux and Windows so VM IP addresses appear
- [Windows VMs](docs/windows-vms.md): creating Windows and Windows Server VMs, VirtIO drivers, TPM, and Secure Boot
- [Containers](docs/containers.md): LXC containers, their snapshots, network adapters, mount points, migration, and cloning
- [Firewall](docs/firewall.md): cluster, node, VM, and container firewall rules, options, IP sets, and security groups
- [Host management](docs/host.md): storage configuration, node networking, node power, cluster status, versions, and updates
- [Cluster features](docs/cluster.md): resource pools, high availability, replication, and SDN
- [Permissions](docs/permissions.md): the privileges and roles each area needs
- [Testing](Tests/TESTING.md): unit tests, and integration tests against a real Proxmox host

## Install from source

```powershell
git clone https://github.com/smoonlee/psproxmox.git
Import-Module ./psproxmox/PSProxmox.psd1
```

## Install from a GitHub Release

Download the release zip, then expand it into your user module folder:

```powershell
$modulePath = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'PowerShell/Modules'
Expand-Archive .\PSProxmox-1.0.0.zip -DestinationPath $modulePath -Force
Import-Module PSProxmox -RequiredVersion 1.0.0 -Force
Get-Command -Module PSProxmox
```

## Connect

API tokens are recommended for automation:

```powershell
$secret = Read-Host 'Token secret' -AsSecureString
$connection = Connect-ProxmoxServer `
    -Server pve01.example.com `
    -ApiTokenId 'root@pam!automation' `
    -ApiTokenSecret $secret `
    -DefaultNode pve01 `
    -Name lab `
    -SkipCertificateCheck
```

Username/password login is also supported:

```powershell
$credential = Get-Credential
Connect-ProxmoxServer -Server pve01.example.com -Credential $credential -DefaultNode pve01
```

Use `-Connection` to target a specific endpoint when multiple Proxmox servers or clusters are connected:

```powershell
Get-ProxmoxVM -Connection $connection
Get-ProxmoxVM -Connection lab
```

## Saved credentials

Saved credentials use Microsoft.PowerShell.SecretManagement. A saved credential can also remember its server, port, default node, and certificate setting, so connecting only needs its name:

```powershell
Save-ProxmoxCredential -Name lab-pve-token -ApiTokenId 'root@pam!automation' -ApiTokenSecret $secret `
    -Server pve01.example.com -DefaultNode pve01 -SkipCertificateCheck
Connect-ProxmoxServer -CredentialName lab-pve-token

Set-ProxmoxCredential -Name lab-pve-token -Server 10.0.0.5   # change saved settings without the secret
Get-ProxmoxCredential
Remove-ProxmoxCredential -Name lab-pve-token
```

## Create a VM

`New-ProxmoxVM` accepts an explicit `-VMId`, but it can also allocate one automatically. It first calls Proxmox's cluster-wide `/cluster/nextid` endpoint, then falls back to `Max(vmid) + 1` from `/cluster/resources` if needed.

Sizes can be given Hyper-V style, in bytes with PowerShell's `GB`/`MB` suffixes:

```powershell
New-ProxmoxVM `
    -Name docker01 `
    -Node pve01 `
    -ProcessorCount 4 `
    -MemoryStartupBytes 8GB `
    -Storage local-lvm `
    -NewVHDSizeBytes 64GB `
    -SwitchName vmbr0 `
    -VlanId 20 `
    -Wait
```

`-MemoryGB`/`-MemoryMB` and `-DiskGB` also work.

The default NIC is equivalent to:

```text
net0=virtio,bridge=vmbr0
```

With VLAN:

```text
net0=virtio,bridge=vmbr0,tag=20
```

Multiple adapters can be supplied with hashtables:

```powershell
New-ProxmoxVM `
    -Name opnsense01 `
    -Node pve01 `
    -ProcessorCount 2 `
    -MemoryGB 4 `
    -NetworkAdapter @(
        @{ Model = 'VirtIO'; Bridge = 'vmbr0' },
        @{ Model = 'VirtIO'; Bridge = 'vmbr1'; VlanId = 20; Trunks = 10,20,30 }
    )
```

Create an ISO-backed VM:

```powershell
New-ProxmoxVM `
    -Name ubuntu-install `
    -Node pve01 `
    -ProcessorCount 4 `
    -MemoryGB 8 `
    -Storage local-lvm `
    -DiskGB 64 `
    -Iso 'local:iso/ubuntu-24.04-live-server-amd64.iso' `
    -Firmware OVMF `
    -QemuGuestAgent `
    -Wait
```

Create a cloud-init VM:

```powershell
$cloudPassword = Read-Host 'Cloud-init password' -AsSecureString

New-ProxmoxVM `
    -Name ubuntu-cloud01 `
    -Node pve01 `
    -ProcessorCount 2 `
    -MemoryGB 4 `
    -Storage local-lvm `
    -DiskGB 40 `
    -CloudInit `
    -CloudInitUser simon `
    -CloudInitPassword $cloudPassword `
    -IPAddress 'dhcp' `
    -NameServer 1.1.1.1,8.8.8.8 `
    -SshPublicKey (Get-Content ~/.ssh/id_rsa.pub) `
    -Wait
```

Clone from a template:

```powershell
New-ProxmoxVM `
    -TemplateVMId 9000 `
    -Name app01 `
    -Node pve01 `
    -Storage local-lvm `
    -FullClone `
    -ProcessorCount 2 `
    -MemoryGB 4 `
    -CloudInit `
    -IPAddress 'dhcp' `
    -Start `
    -Wait
```

## Discovery

```powershell
Get-ProxmoxNode
Get-ProxmoxStorage -Node pve01
Get-ProxmoxISO -Node pve01 -Storage local
Get-ProxmoxNetworkBridge -Node pve01
```

## View and change VMs

`Get-ProxmoxVM` and `Set-ProxmoxVM` work like Hyper-V's `Get-VM` and `Set-VM`. IP addresses appear for running VMs with the [QEMU guest agent](docs/guest-agent.md) installed and enabled:

```powershell
Get-ProxmoxVM
Get-ProxmoxVM web*
```

```text
State   VMId Name  CPUUsage(%) MemoryAssigned(M) Uptime     IPAddress  Node
-----   ---- ----  ----------- ----------------- ------     ---------  ----
Running  101 web01          12              3890 2.04:13:51 10.0.20.15 pve01
```

```powershell
Set-ProxmoxVM -VMId 101 -ProcessorCount 4 -MemoryStartupBytes 8GB
Set-ProxmoxVM -VMId 101 -DynamicMemory -MemoryMinimumBytes 2GB -Notes 'Web tier' -PassThru
Get-ProxmoxVM web* | Set-ProxmoxVM -AutomaticStartAction Start
```

## VM lifecycle

VM commands accept VM objects from the pipeline and act on each VM on its own node:

```powershell
Get-ProxmoxVM web* | Stop-ProxmoxVM -Shutdown -Wait
Start-ProxmoxVM -VMId 101 -Node pve01 -Wait
Stop-ProxmoxVM -VMId 101 -Node pve01 -Shutdown -Wait
Restart-ProxmoxVM -VMId 101 -Node pve01 -Wait
Suspend-ProxmoxVM -VMId 101 -Wait; Resume-ProxmoxVM -VMId 101 -Wait
Move-ProxmoxVM -VMId 101 -DestinationNode pve02 -Wait
Remove-ProxmoxVM -VMId 101 -Node pve01 -Wait
```

## Disks, DVD drives, and snapshots

```powershell
Add-ProxmoxVMHardDiskDrive -VMId 101 -Storage local-lvm -SizeBytes 100GB
Get-ProxmoxVMHardDiskDrive -VMId 101 | Where-Object Name -EQ scsi0 | Resize-ProxmoxVMHardDiskDrive -SizeBytes 200GB

Add-ProxmoxVMDvdDrive -VMId 101 -Path local:iso/virtio-win.iso
Get-ProxmoxVMDvdDrive -VMId 101 | Set-ProxmoxVMDvdDrive -Path $null

Checkpoint-ProxmoxVM -VMId 101 -SnapshotName before-upgrade
Get-ProxmoxVMSnapshot -VMId 101 -Name before-upgrade | Restore-ProxmoxVMSnapshot
```

Snapshots need storage that supports them, such as LVM-thin, ZFS, or qcow2 disks. `Move-ProxmoxVMStorage -VMId 101 -DestinationStorage local-lvm` moves a VM's disks there.

## Backups

```powershell
Backup-ProxmoxVM -VMId 101 -Storage local -PassThru
Get-ProxmoxBackup -VMId 101 | Select-Object -First 1 | Restore-ProxmoxBackup -VMId 9101 -Unique -Wait
```

## Containers

```powershell
Get-ProxmoxContainerTemplate -Available -Name 'debian-12-standard*' | Save-ProxmoxContainerTemplate
$template = Get-ProxmoxContainerTemplate -Name 'debian-12-standard*'
New-ProxmoxContainer -Name ct01 -Template $template.VolumeId -Storage local-lvm -Password (Read-Host -AsSecureString) -Start -Wait
Get-ProxmoxContainer
```

## Users, API tokens, and permissions

```powershell
New-ProxmoxUser automation@pve
New-ProxmoxApiToken automation@pve deploy -SaveAs lab-deploy | Grant-ProxmoxPermission -Role PVEVMAdmin, PVEDatastoreUser
Get-ProxmoxPermission
```

## VM networking

```powershell
Get-ProxmoxVMNetworkAdapter -VMId 101 -Node pve01

Add-ProxmoxVMNetworkAdapter `
    -VMId 101 `
    -Node pve01 `
    -Index 1 `
    -Bridge vmbr1 `
    -VlanId 30 `
    -Model VirtIO

Set-ProxmoxVMNetworkAdapter -VMId 101 -Node pve01 -Index 1 -Bridge vmbr1 -Trunks 10,20,30
Remove-ProxmoxVMNetworkAdapter -VMId 101 -Node pve01 -Index 1
```

## Tasks

Proxmox mutating API calls often return a UPID. Use `Wait-ProxmoxTask` to wait for one, or `Get-ProxmoxTask` to see task history:

```powershell
$upid = Start-ProxmoxVM -VMId 101 -Node pve01
Wait-ProxmoxTask -UPID $upid
Get-ProxmoxTask -Failed -Since (Get-Date).AddDays(-1)
```

## Development

```powershell
Install-Module Pester -Scope CurrentUser -Force -SkipPublisherCheck
Invoke-Pester

Install-Module PSScriptAnalyzer -Scope CurrentUser
'./PSProxmox.psm1', './Public', './Private', './tools' | ForEach-Object { Invoke-ScriptAnalyzer -Path $_ -Recurse -Settings ./PSScriptAnalyzerSettings.psd1 }
```

Pester 5 or later is required; the Pester 3.4 that ships with Windows can't run these tests. The unit tests also check that every command has complete help.

CI runs PSScriptAnalyzer, then Pester on Windows, Ubuntu, and macOS with PowerShell 7.

Opt-in integration tests against a real Proxmox host, including how to create and store an API token, are described in [Tests/TESTING.md](Tests/TESTING.md).

## Releases

Releases are tracked with `CHANGELOG.md` and GitHub Releases. The release workflow validates that the module manifest version and changelog entry match the release version, runs Pester, packages the module into a zip file, and attaches it to the GitHub release.

PSProxmox isn't published to the PowerShell Gallery yet; install it from the GitHub Release zip as shown above.
