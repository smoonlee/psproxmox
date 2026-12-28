# Command reference

Every PSProxmox command works against a connection created by `Connect-ProxmoxServer`. Most commands also accept these common parameters:

| Parameter | Description |
| --- | --- |
| `-Connection` | A connection object, or the name you gave it with `-Name`. If omitted, the default connection is used. |
| `-Node` | The Proxmox node to target. If omitted, the connection's `-DefaultNode` is used. |
| `-Wait` | For commands that start a Proxmox task: wait for it to finish and return the final task status instead of the UPID. |
| `-TimeoutSeconds` | Maximum time `-Wait` waits for a task. Default `600`. |

Commands that change state support `-WhatIf` and `-Confirm`. `Remove-ProxmoxVM` asks for confirmation by default.

Every command has built-in help: `Get-Help New-ProxmoxVM -Full`. See [architecture.md](architecture.md) for how connections, authentication, and tasks work.

- [Connections](#connections): `Connect-ProxmoxServer`, `Disconnect-ProxmoxServer`, `Get-ProxmoxConnection`
- [Saved credentials](#saved-credentials): `Save-ProxmoxCredential`, `Set-ProxmoxCredential`, `Get-ProxmoxCredential`, `Remove-ProxmoxCredential`
- [Discovery and ISO images](#discovery): `Get-ProxmoxNode`, `Get-ProxmoxStorage`, `Get-ProxmoxISO`, `Save-ProxmoxISO`, `Send-ProxmoxISO`, `Remove-ProxmoxISO`, `Get-ProxmoxNetworkBridge`
- [Virtual machines](#virtual-machines): `Get-ProxmoxVM`, `New-ProxmoxVM`, `Set-ProxmoxVM`, `Start-ProxmoxVM`, `Stop-ProxmoxVM`, `Restart-ProxmoxVM`, `Suspend-ProxmoxVM`, `Resume-ProxmoxVM`, `Save-ProxmoxVM`, `Move-ProxmoxVM`, `Move-ProxmoxVMStorage`, `ConvertTo-ProxmoxVMTemplate`, `Connect-ProxmoxVM`, `Measure-ProxmoxVM`, `Unlock-ProxmoxVM`, `Remove-ProxmoxVM`
- [VM hard disks](#vm-hard-disks): `Get-ProxmoxVMHardDiskDrive`, `Add-ProxmoxVMHardDiskDrive`, `Resize-ProxmoxVMHardDiskDrive`, `Remove-ProxmoxVMHardDiskDrive`
- [VM DVD drives](#vm-dvd-drives): `Get-ProxmoxVMDvdDrive`, `Add-ProxmoxVMDvdDrive`, `Set-ProxmoxVMDvdDrive`, `Remove-ProxmoxVMDvdDrive`
- [VM snapshots](#vm-snapshots): `Checkpoint-ProxmoxVM`, `Get-ProxmoxVMSnapshot`, `Restore-ProxmoxVMSnapshot`, `Remove-ProxmoxVMSnapshot`
- [VM network adapters](#vm-network-adapters): `Get-ProxmoxVMNetworkAdapter`, `Add-ProxmoxVMNetworkAdapter`, `Set-ProxmoxVMNetworkAdapter`, `Remove-ProxmoxVMNetworkAdapter`
- [Guest agent](#guest-agent): `Invoke-ProxmoxVMGuestCommand`, `Get-ProxmoxVMGuestInfo`
- [Backups](#backups): `Backup-ProxmoxVM`, `Get-ProxmoxBackup`, `Restore-ProxmoxBackup`, `Remove-ProxmoxBackup`, `Invoke-ProxmoxBackupPrune`, `Get-ProxmoxBackupJob`, `New-ProxmoxBackupJob`, `Set-ProxmoxBackupJob`, `Remove-ProxmoxBackupJob`
- [Containers](#containers): `Get-ProxmoxContainer`, `New-ProxmoxContainer`, `Set-ProxmoxContainer`, `Start-ProxmoxContainer`, `Stop-ProxmoxContainer`, `Restart-ProxmoxContainer`, `Remove-ProxmoxContainer`, `Get-ProxmoxContainerTemplate`, `Save-ProxmoxContainerTemplate`
- [Users, API tokens, and permissions](#users-api-tokens-and-permissions): `Get-ProxmoxUser`, `New-ProxmoxUser`, `Set-ProxmoxUser`, `Remove-ProxmoxUser`, `Get-ProxmoxGroup`, `New-ProxmoxGroup`, `Remove-ProxmoxGroup`, `Add-ProxmoxGroupMember`, `Remove-ProxmoxGroupMember`, `Get-ProxmoxApiToken`, `New-ProxmoxApiToken`, `Remove-ProxmoxApiToken`, `Get-ProxmoxRole`, `Get-ProxmoxPermission`, `Grant-ProxmoxPermission`, `Revoke-ProxmoxPermission`
- [Tasks](#tasks): `Get-ProxmoxTask`, `Wait-ProxmoxTask`, `Stop-ProxmoxTask`

These areas have their own pages:

- [Containers](containers.md): every LXC container command, including snapshots, network adapters, mount points, migration, cloning, and `Unlock-ProxmoxContainer`
- [Firewall](firewall.md): `Get-`/`New-`/`Set-`/`Remove-ProxmoxFirewallRule`, firewall options, IP sets, and security groups
- [Host management](host.md): storage configuration, node network interfaces, node power, cluster status, versions, and updates
- [Cluster features](cluster.md): resource pools, high availability, replication, and SDN

The privileges each area needs are listed in [permissions.md](permissions.md).

---

## Connections

### Connect-ProxmoxServer

Creates a connection to a Proxmox VE server and registers it for later commands. The first connection becomes the default.

| Parameter | Type | Default | Description |
| --- | --- | --- | --- |
| `-Server` | string | *required* | Host name or IP address. A leading `https://` is removed. Optional with `-CredentialName` if the credential has a saved server. |
| `-Port` | int | `8006` | API port. |
| `-ApiTokenId` | string | | Full token ID, for example `root@pam!automation`. Use together with `-ApiTokenSecret`. |
| `-ApiTokenSecret` | SecureString | | Token secret. |
| `-Credential` | PSCredential | | User name (with realm, for example `root@pam`) and password. Logs in immediately to get a ticket, which is renewed automatically before it expires after two hours. |
| `-CredentialName` | string | | Name of a credential saved with `Save-ProxmoxCredential`. Its saved server, port, default node, and certificate setting are used unless you pass those parameters explicitly. |
| `-Vault` | string | | SecretManagement vault to read `-CredentialName` from. |
| `-Name` | string | server name | Name used to refer to this connection with `-Connection`. |
| `-DefaultNode` | string | | Node used when a command is called without `-Node`. |
| `-SkipCertificateCheck` | switch | | Accept self-signed certificates. |
| `-Default` | switch | | Make this the default connection even if another exists. |

Output: `PSProxmox.Connection`.

```powershell
$secret = Read-Host 'Token secret' -AsSecureString
Connect-ProxmoxServer -Server pve01.lab -ApiTokenId 'root@pam!automation' -ApiTokenSecret $secret -DefaultNode pve01 -SkipCertificateCheck

Connect-ProxmoxServer -Server pve01.lab -CredentialName lab-pve-token -DefaultNode pve01 -Name lab

# With the server and node saved on the credential
Connect-ProxmoxServer -CredentialName lab-pve-token
```

### Disconnect-ProxmoxServer

Removes a connection from the session. If it was the default, another remaining connection becomes the default. Accepts connections from the pipeline.

```powershell
Disconnect-ProxmoxServer -Connection lab
Get-ProxmoxConnection | Disconnect-ProxmoxServer
```

### Get-ProxmoxConnection

Lists connections in the current session, or returns one by `-Name`. Returns nothing if the name isn't found.

```powershell
Get-ProxmoxConnection
Get-ProxmoxConnection -Name lab
```

---

## Saved credentials

These commands use [Microsoft.PowerShell.SecretManagement](https://learn.microsoft.com/powershell/utility-modules/secretmanagement/overview). Install it and register a vault first. See [Tests/TESTING.md](../Tests/TESTING.md) for a walkthrough.

A saved credential can also remember which server to connect to. The server, port, default node, and certificate setting are stored as vault metadata next to the secret. Metadata isn't encrypted the way the secret is, so don't put anything sensitive in it. It needs a vault that supports metadata, such as Microsoft.PowerShell.SecretStore.

### Save-ProxmoxCredential

Saves an API token or a PSCredential under a name, optionally with the connection settings to use with it.

| Parameter | Type | Description |
| --- | --- | --- |
| `-Name` | string | Name to save under. Required. |
| `-ApiTokenId` / `-ApiTokenSecret` | string / SecureString | API token to save. |
| `-Credential` | PSCredential | User name and password to save. |
| `-Server` | string | Server to connect to with this credential. |
| `-Port` | int | API port, if not `8006`. |
| `-DefaultNode` | string | Default node for the connection. |
| `-SkipCertificateCheck` | switch | Accept self-signed certificates when connecting. |
| `-Vault` | string | Vault to save to. Defaults to the default vault. |

```powershell
$secret = Read-Host 'Token secret' -AsSecureString
Save-ProxmoxCredential -Name lab-pve-token -ApiTokenId 'root@pam!automation' -ApiTokenSecret $secret `
    -Server 172.18.131.146 -DefaultNode pve -SkipCertificateCheck

Connect-ProxmoxServer -CredentialName lab-pve-token
```

### Set-ProxmoxCredential

Changes the connection settings saved with a credential without re-entering the secret. Only the settings you pass change. To stop skipping certificate checks, pass `-SkipCertificateCheck:$false`.

```powershell
Set-ProxmoxCredential -Name lab-pve-token -Server 172.18.131.146 -DefaultNode pve -SkipCertificateCheck
```

### Get-ProxmoxCredential

Lists saved secrets with any saved connection settings. `-Name` accepts wildcards and defaults to `*`.

```powershell
Get-ProxmoxCredential
```

```text
Name          Type      Server         Port DefaultNode SkipCertificateCheck VaultName
----          ----      ------         ---- ----------- -------------------- ---------
lab-pve-token Hashtable 172.18.131.146      pve                         True LocalStore
```

### Remove-ProxmoxCredential

Deletes a saved credential. If `-Vault` is omitted, it finds the vault holding the credential, and throws if the name exists in more than one vault.

```powershell
Remove-ProxmoxCredential -Name lab-pve-token
```

---

## Discovery

### Get-ProxmoxNode

Lists the nodes in the cluster, like Hyper-V's `Get-VMHost`. `-Name` filters by name and supports wildcards.

Output: `PSProxmox.Node` with `Name`, `Status` (`Online` or `Offline`), `CPUUsage` (percent), `LogicalProcessorCount`, `MemoryCapacity` and `MemoryUsed` (bytes), `Uptime`, and `Connection`. Nodes pipe into `Get-ProxmoxVM`.

```text
Status Name CPUUsage(%) LogicalProcessorCount MemoryUsed(M) MemoryCapacity(M) Uptime
------ ---- ----------- --------------------- ------------- ----------------- ------
Online pve           14                     4          3652              3913 00:44:35
```

```powershell
Get-ProxmoxNode
Get-ProxmoxNode -Name pve01 | Get-ProxmoxVM
```

### Get-ProxmoxStorage

Lists storage. With `-Node`, returns the storage available on that node including usage; without it, returns the cluster-wide storage configuration.

| Parameter | Description |
| --- | --- |
| `-Node` | Node to query. Unlike most commands, this does **not** fall back to `-DefaultNode`. |
| `-Content` | Only storage that can hold this content type, for example `images`, `iso`, `rootdir`, `backup`. Applies with `-Node`. |
| `-Name` | Return a single storage by name. |

```powershell
Get-ProxmoxStorage -Node pve01 -Content images
```

### Get-ProxmoxISO

Lists ISO images on a storage. `-Storage` defaults to `local`. `-Name` matches part of the volume ID or file name.

```powershell
Get-ProxmoxISO -Node pve01 -Storage local -Name ubuntu
```

### Save-ProxmoxISO

Has the node download an ISO image from an `http` or `https` URL straight onto storage, without passing through your computer.

| Parameter | Default | Description |
| --- | --- | --- |
| `-Uri` | *required* | URL to download. |
| `-FileName` | last part of the URL | Name to save as. Must end in `.iso` or `.img`. |
| `-Storage` | `local` | ISO storage. |
| `-Checksum` / `-ChecksumAlgorithm` | / `sha256` | Verify the download. |
| `-SkipCertificateCheck` | | Don't validate the download server's certificate. |
| `-PassThru` | | Wait and return the ISO. |

Downloading needs `Datastore.AllocateTemplate` on the storage and `Sys.Audit` and `Sys.Modify` on the node, which `PVEVMAdmin` doesn't include. See [permissions.md](permissions.md).

```powershell
Save-ProxmoxISO -Uri https://fedorapeople.org/groups/virt/virtio-win/direct-downloads/stable-virtio/virtio-win.iso -PassThru
```

### Send-ProxmoxISO

Uploads a `.iso` or `.img` file from your computer to an ISO storage. The image keeps its file name. Needs `Datastore.AllocateTemplate` on the storage.

```powershell
Send-ProxmoxISO -Path .\Win11_English_x64.iso -Storage local -PassThru
Get-ChildItem D:\isos\*.iso | Send-ProxmoxISO -Wait
```

### Remove-ProxmoxISO

Deletes an ISO image. Accepts `Get-ProxmoxISO` output from the pipeline. Prompts for confirmation unless you pass `-Confirm:$false`.

```powershell
Get-ProxmoxISO -Name ubuntu-22 | Remove-ProxmoxISO
```

### Get-ProxmoxNetworkBridge

Lists Linux bridges on a node, with the VM and container network cards connected to each. `-Name` returns a single bridge.

Each bridge has Proxmox's fields (`iface`, `cidr`, `bridge_ports`, `active`, …) plus:

| Property | Description |
| --- | --- |
| `MacAddresses` | MAC addresses of the guest network cards on the bridge. |
| `VMNetworkAdapters` | One object per guest network card on the bridge, with `VMId`, `VMName`, `GuestType` (`VM` or `Container`), `Name` (`net0`), `MacAddress`, and `VlanId`. |

Proxmox doesn't report the host's own MAC addresses, so the bridges' and physical ports' MACs aren't included. Reading guest network cards costs one API call per VM or container on the node.

```text
Name  Active CIDR              Ports MacAddresses
----  ------ ----              ----- ------------
vmbr0 True   172.18.131.146/20 nic0  BC:24:11:A2:12:FE, BC:24:11:01:CA:15
vmbr1 True                           BC:24:11:09:76:D0
```

```powershell
Get-ProxmoxNetworkBridge -Node pve01
(Get-ProxmoxNetworkBridge -Name vmbr0).VMNetworkAdapters
```

---

## Virtual machines

The VM commands mirror Hyper-V's `Get-VM`, `New-VM`, and `Set-VM`. See [Coming from Hyper-V](hyper-v.md) for a side-by-side mapping.

Commands that take `-VMId` also take `-VMId`, `-Node`, and `-Connection` from the pipeline by property name. Piping VM objects therefore acts on each VM on its own node, even across a cluster:

```powershell
Get-ProxmoxVM -Name 'test-*' | Stop-ProxmoxVM -Shutdown -Wait
```

### Get-ProxmoxVM

Lists QEMU virtual machines in the cluster, or gets specific ones by name or ID. LXC containers are not included.

| Parameter | Description |
| --- | --- |
| `-Name` | One or more names (position 0). Supports wildcards. An exact name that matches nothing writes a non-terminating error; a wildcard that matches nothing returns nothing. |
| `-VMId` | One or more VM IDs. Accepted from the pipeline. An ID that matches nothing writes a non-terminating error. |
| `-Node` | Only VMs on this node. Accepted from the pipeline, so `Get-ProxmoxNode \| Get-ProxmoxVM` works. Unlike most commands, this does **not** fall back to `-DefaultNode`; without it, all nodes are searched. |

Output: `PSProxmox.VM`. By default it's shown as a table like Hyper-V's `Get-VM`:

```text
State   VMId Name      CPUUsage(%) MemoryAssigned(M) Uptime   IPAddress  Node
-----   ---- ----      ----------- ----------------- ------   ---------  ----
Running  100 vm-ubuntu          60              1816 00:04:03 10.0.20.15 pve
```

| Property | Type | Description |
| --- | --- | --- |
| `Name`, `VMId`, `Node` | | Identity and location. |
| `State` | string | `Running`, `Stopped`, or `Paused`. |
| `CPUUsage` | int | CPU usage as a percentage of the VM's vCPUs. |
| `ProcessorCount` | int | Total vCPUs (sockets × cores). |
| `MemoryAssigned` | long | Memory in use, in bytes. `0` when stopped. |
| `MemoryStartup`, `MemoryMaximum` | long | Configured memory, in bytes. |
| `MemoryMinimum` | long | Balloon floor in bytes when dynamic memory is on; otherwise the configured memory. |
| `DynamicMemoryEnabled` | bool | `$true` when a balloon floor below the configured memory is set. |
| `Uptime` | TimeSpan | |
| `AutomaticStartAction` | string | `Start` if the VM starts with the host, otherwise `Nothing`. |
| `Notes` | string | The VM's notes (Proxmox description). |
| `Tags` | string[] | Proxmox tags. |
| `Firmware`, `Machine`, `OperatingSystem` | string | `SeaBIOS`/`OVMF`, machine type, Proxmox OS type. |
| `QemuGuestAgent` | bool | Whether the guest agent is enabled. |
| `IsTemplate` | bool | Whether the VM is a template. |
| `Lock` | string | Proxmox lock, for example `backup` or `clone`, if any. |
| `IPAddresses` | string[] | IP addresses reported by the QEMU guest agent for the VM's NICs, IPv4 first; loopback and link-local addresses are left out. The table's `IPAddress` column shows the first one. Empty unless the VM is running with the guest agent enabled and installed; see [QEMU guest agent](guest-agent.md). Reading them needs `VM.GuestAgent.Audit` (Proxmox VE 9, included in `PVEAuditor` and `PVEVMAdmin`) or `VM.Monitor` (VE 8). |
| `NetworkAdapters` | object[] | Same objects as `Get-ProxmoxVMNetworkAdapter`, plus each NIC's `IPAddresses`. |
| `HardDrives` | object[] | Same objects as `Get-ProxmoxVMHardDiskDrive`. |
| `DVDDrives` | object[] | Same objects as `Get-ProxmoxVMDvdDrive`. |
| `Configuration` | object | The raw Proxmox VM configuration, for settings not surfaced above. |
| `Connection` | string | Name of the connection the VM came from. |

Details come from each VM's configuration and live status, so they're accurate immediately after creating, renaming, or starting a VM. That costs two API calls per VM, plus one for each running VM with the guest agent enabled; on large clusters, narrow the search with `-VMId` or `-Node`. `-Name` is matched against each VM's current name, so it doesn't reduce the number of calls.

```powershell
Get-ProxmoxVM
Get-ProxmoxVM web*
Get-ProxmoxVM -VMId 101, 102
Get-ProxmoxVM | Where-Object State -EQ Running | Sort-Object MemoryAssigned -Descending
(Get-ProxmoxVM -VMId 101).Configuration.scsi0
```

### New-ProxmoxVM

Creates a VM from scratch, or clones one from a template with `-TemplateVMId`.

If `-VMId` is omitted, the next free ID is allocated from the cluster. If you supply `-VMId` and it's already in use, the command throws before creating anything.

**Identity and placement**

| Parameter | Default | Description |
| --- | --- | --- |
| `-Name` | *required* | VM name. |
| `-VMId` | next free ID | VM ID. |
| `-TemplateVMId` | | Clone from this template instead of creating from scratch. |
| `-FullClone` | | With `-TemplateVMId`, make a full copy instead of a linked clone. |
| `-Description` (alias `-Notes`) | | VM notes. |
| `-Tag` | | One or more Proxmox tags. |

**Hardware**

| Parameter | Default | Description |
| --- | --- | --- |
| `-ProcessorCount` | `1` | CPU cores (1–1024). |
| `-MemoryStartupBytes` | 1 GB | Memory in bytes, for example `4GB`. Must be whole megabytes. |
| `-MemoryMB` / `-MemoryGB` | | Memory in MB or GB. Use only one memory parameter. |
| `-Storage` | | Storage for the disk, EFI disk, TPM state, and cloud-init drive, and the target storage for a clone. Required with a disk size, `-SecureBoot`, or `-TpmVersion`. |
| `-DiskSizeBytes` (alias `-NewVHDSizeBytes`) | | Size of the first disk in bytes, for example `64GB`. Must be whole gigabytes. |
| `-DiskGB` | | Size of the first disk in GB. Use instead of `-DiskSizeBytes`. |
| `-DiskInterface` | `SCSI` | `SCSI`, `VirtIOBlock`, `SATA`, or `IDE`. |
| `-DiskFormat` | storage default | `Raw`, `Qcow2`, or `Vmdk`. |
| `-SSD` / `-Discard` | | Emulate an SSD / enable TRIM. |
| `-ScsiController` | `VirtIOScsiSingle` | `VirtIOScsiSingle`, `VirtIOScsiPci`, `LSILogic`, `LSILogicSAS`, `MegaSAS`, `PVScsi`. |
| `-Firmware` | `SeaBIOS` | `SeaBIOS` or `OVMF` (UEFI). With `OVMF` and `-Storage`, an EFI disk is added so UEFI settings persist. |
| `-SecureBoot` | | Enroll Secure Boot keys on the EFI disk. Requires `-Firmware OVMF` and `-Storage`. |
| `-TpmVersion` | | Add a TPM state disk: `v2.0` or `v1.2`. Requires `-Storage`. |
| `-Machine` | | Machine type, for example `q35`. |
| `-OperatingSystem` | | Proxmox OS type, for example `l26` (Linux) or `win11`. For `win11`, `-Firmware OVMF`, `-Machine q35`, `-SecureBoot`, and `-TpmVersion v2.0` are the defaults; pass any of them to override. See [Windows VMs](windows-vms.md). |
| `-QemuGuestAgent` | | Enable the QEMU guest agent. See [QEMU guest agent](guest-agent.md). |

**Boot media**

| Parameter | Description |
| --- | --- |
| `-Iso` | One or more ISO volumes to attach as CD/DVD drives, for example `local:iso/win11.iso`, `local:iso/virtio-win.iso`. They go on `ide2`, then `ide0` and `ide1`. The VM boots from the first ISO, then the disk, unless `-BootOrder` is given. When cloning, only one ISO can be attached and the boot order isn't changed. |
| `-BootOrder` | Raw Proxmox boot order, for example `order=scsi0;ide2`. |

**Cloud-init**

| Parameter | Description |
| --- | --- |
| `-CloudInit` | Add a cloud-init drive. It goes on `-CloudInitStorage`, else `-Storage`, else `local-lvm`. |
| `-CloudInitUser` / `-CloudInitPassword` | Default user and password. |
| `-IPAddress` | `dhcp`, or a CIDR address such as `10.0.0.5/24`. |
| `-Gateway` | Gateway for a static `-IPAddress`. |
| `-NameServer` | One or more DNS servers. |
| `-SearchDomain` | DNS search domain. |
| `-SshPublicKey` | One or more SSH public keys. |

**Networking.** By default the VM gets one VirtIO NIC on `vmbr0`. Use the single-NIC parameters below, or `-NetworkAdapter` for several NICs.

| Parameter | Default | Description |
| --- | --- | --- |
| `-Bridge` (alias `-SwitchName`) | `vmbr0` | Bridge for `net0`. |
| `-NetworkModel` | `VirtIO` | `VirtIO`, `E1000`, `E1000E`, `RTL8139`, `VMXNET3`. |
| `-VlanId`, `-MacAddress`, `-Firewall`, `-Mtu`, `-RateLimitMbps`, `-Trunks`, `-LinkDown` | | Same as [`Add-ProxmoxVMNetworkAdapter`](#add-proxmoxvmnetworkadapter). |
| `-NetworkAdapter` | | Array of hashtables, one per NIC (`net0`, `net1`, …). Keys: `Model`, `Bridge`, `VlanId`, `MacAddress`, `Firewall`, `Mtu`, `RateLimitMbps`, `Trunks`, `LinkDown`. |

**Execution**

| Parameter | Description |
| --- | --- |
| `-Start` | Start the VM after creating it. |
| `-Wait` / `-TimeoutSeconds` | Wait for each Proxmox task (create, or clone + configure + start). |

Output: `PSProxmox.VMCreateResult` with `VMId`, `Name`, `Node`, `UPID`, `TemplateVMId`, `Connection`, and `Task` when `-Wait` is used.

When cloning, the clone keeps the template's hardware, firmware, and network settings. Only the settings you pass explicitly, such as `-ProcessorCount`, `-MemoryStartupBytes`, cloud-init options, or network options, are applied after the clone finishes; then the VM is started if `-Start` was given. Disk parameters can't be used with `-TemplateVMId`. If any settings are applied or `-Start` is given, the command waits for the clone task even without `-Wait`, because Proxmox locks the VM while cloning.

To get the full VM object after creating it, pipe the result to `Get-ProxmoxVM`:

```powershell
New-ProxmoxVM -Name web01 -MemoryStartupBytes 4GB -Wait | Get-ProxmoxVM
```

```powershell
New-ProxmoxVM -Name web01 -ProcessorCount 2 -MemoryStartupBytes 4GB -Storage local-lvm -NewVHDSizeBytes 32GB `
    -Iso 'local:iso/ubuntu-24.04-live-server-amd64.iso' -Firmware OVMF -QemuGuestAgent -Wait

New-ProxmoxVM -TemplateVMId 9000 -Name app01 -Storage local-lvm -FullClone `
    -CloudInit -IPAddress dhcp -SshPublicKey (Get-Content ~/.ssh/id_ed25519.pub) -Start -Wait
```

### Set-ProxmoxVM

Changes VM settings, like Hyper-V's `Set-VM`. Only the settings you specify are changed. Changes are applied immediately; for a running VM, Proxmox may keep some changes (such as CPU or memory without hotplug) pending until the VM is restarted.

| Parameter | Description |
| --- | --- |
| `-VMId` | VM to change. Accepted from the pipeline, along with `-Node` and `-Connection`. |
| `-ProcessorCount` | Total vCPUs. Sets the VM to one socket with this many cores. |
| `-MemoryStartupBytes` | Configured memory in bytes, for example `8GB`. |
| `-MemoryMinimumBytes` | Minimum memory for ballooning. Setting it below the configured memory enables dynamic memory. |
| `-DynamicMemory` | Enable dynamic memory. Requires `-MemoryMinimumBytes`, since Proxmox needs an explicit floor. |
| `-StaticMemory` | Disable dynamic memory by removing the balloon floor. |
| `-NewVMName` | Rename the VM. |
| `-Notes` (alias `-Description`) | VM notes. Pass `''` to clear them. |
| `-AutomaticStartAction` | `Start` to start the VM with the host, `Nothing` to not. |
| `-Tag` | Replace the VM's tags. Pass `@()` to clear them. |
| `-QemuGuestAgent` | `$true` or `$false` to enable or disable the QEMU guest agent. Takes effect after the VM is shut down and started from Proxmox. |
| `-CloudInitUser`, `-CloudInitPassword` | Cloud-init user and password. |
| `-IPAddress`, `-Gateway` | Cloud-init IP configuration for `net0`: `dhcp` or a CIDR address, plus a gateway. `-Gateway` needs `-IPAddress`. |
| `-NameServer`, `-SearchDomain` | Cloud-init DNS settings. |
| `-SshPublicKey` | Cloud-init SSH keys, replacing the current ones. |

| `-CpuType` | CPU type presented to the guest, for example `host`, or `x86-64-v2-AES` for migration between different CPUs. |
| `-BootOrder` | Devices to boot from, in order, for example `scsi0, ide2, net0`. `@()` returns to the default. |
| `-Firmware`, `-Storage` | `SeaBIOS` or `OVMF`. Switching to OVMF adds an EFI disk on `-Storage` if the VM has none. |
| `-Machine` | Machine type, for example `q35`. `''` returns to the default. |
| `-OperatingSystem` | Proxmox guest OS type, for example `l26` or `win11`. |

Cloud-init changes apply the next time the VM starts. Pass `''` or `@()` to clear a cloud-init setting.
| `-PassThru` | Return the updated `PSProxmox.VM`. |

```powershell
Set-ProxmoxVM -VMId 101 -ProcessorCount 4 -MemoryStartupBytes 8GB
Set-ProxmoxVM -VMId 101 -DynamicMemory -MemoryMinimumBytes 2GB -PassThru
Get-ProxmoxVM web* | Set-ProxmoxVM -AutomaticStartAction Start -Tag web, prod
```

### Start-, Stop-, Restart-, Suspend-, Resume-, and Save-ProxmoxVM

Power commands. Each returns the task UPID, or the final task status with `-Wait`.

| Command | Hyper-V equivalent | Effect |
| --- | --- | --- |
| `Start-ProxmoxVM` | `Start-VM` | Starts the VM, or resumes it from a state saved with `Save-ProxmoxVM`. |
| `Stop-ProxmoxVM` | `Stop-VM -TurnOff` | Powers off immediately. Add `-Shutdown` to request a clean guest shutdown instead, like `Stop-VM`. |
| `Restart-ProxmoxVM` | `Restart-VM` | Requests a guest reboot. |
| `Suspend-ProxmoxVM` | `Suspend-VM` | Pauses the VM in memory. `Get-ProxmoxVM` shows it as `Paused`. |
| `Resume-ProxmoxVM` | `Resume-VM` | Continues a paused VM. |
| `Save-ProxmoxVM` | `Save-VM` | Writes the VM's memory to storage and stops it. |

```powershell
Start-ProxmoxVM -VMId 101 -Wait
Stop-ProxmoxVM -VMId 101 -Shutdown -Wait
Get-ProxmoxVM test-* | Restart-ProxmoxVM
Suspend-ProxmoxVM -VMId 101 -Wait; Resume-ProxmoxVM -VMId 101 -Wait
```

### Move-ProxmoxVM

Migrates a VM to another node in the cluster, like Hyper-V's `Move-VM`. Running VMs are live-migrated; stopped VMs are moved offline.

| Parameter | Description |
| --- | --- |
| `-DestinationNode` (alias `-DestinationHost`) | Node to move the VM to. |
| `-IncludeStorage` | Copy disks on local storage to the destination. Needed for VMs whose disks aren't on shared storage. |
| `-DestinationStorage` | Storage on the destination node for copied disks. |
| `-Wait` / `-TimeoutSeconds` | Wait for the migration. The timeout defaults to 3600 seconds. |

```powershell
Move-ProxmoxVM -VMId 101 -DestinationNode pve02 -Wait
Get-ProxmoxVM -Node pve01 | Move-ProxmoxVM -DestinationNode pve02 -IncludeStorage -DestinationStorage local-lvm
```

### Move-ProxmoxVMStorage

Moves a VM's disks to another storage, like Hyper-V's `Move-VMStorage`. Running VMs can be moved.

Without `-ControllerLocation`, every hard disk and the EFI and TPM state disks are moved; disks already on the destination are skipped. Each move waits for the previous one, because Proxmox locks the VM during a move. The source volumes are deleted afterwards unless you pass `-KeepSource`, which leaves them on the VM as unused disks.

| Parameter | Description |
| --- | --- |
| `-DestinationStorage` | Storage to move to. |
| `-ControllerType`, `-ControllerLocation` | Move one disk only. Accepted from `Get-ProxmoxVMHardDiskDrive` output. |
| `-Format` | `Raw`, `Qcow2`, or `Vmdk` on the destination. |
| `-KeepSource` | Keep the source volumes. |
| `-Wait` / `-TimeoutSeconds` | Wait for the move. The timeout defaults to 3600 seconds per disk. |

```powershell
Move-ProxmoxVMStorage -VMId 100 -DestinationStorage local-lvm -Wait
```

Moving disks off thick LVM onto LVM-thin is how a VM becomes able to take snapshots.

### ConvertTo-ProxmoxVMTemplate

Turns a stopped VM into a template that `New-ProxmoxVM -TemplateVMId` can clone. This can't be undone. Prompts for confirmation unless you pass `-Confirm:$false`.

```powershell
ConvertTo-ProxmoxVMTemplate -VMId 9000 -Wait
New-ProxmoxVM -TemplateVMId 9000 -Name app01 -FullClone -Storage local-lvm -Start
```

### Connect-ProxmoxVM

Opens the VM's console in your default browser, like Hyper-V's Virtual Machine Connection. It's the same page the web UI opens, so the browser must be signed in to the Proxmox web UI; API tokens don't sign the browser in. `-Viewer` chooses `NoVnc` (default) or `XtermJs` for VMs with a serial console. `-PassThru -WhatIf` returns the URL without opening it.

```powershell
Get-ProxmoxVM web01 | Connect-ProxmoxVM
```

### Measure-ProxmoxVM

Summarizes a VM's usage over a period, like Hyper-V's `Measure-VM`. `-Timeframe` is `Hour` (default), `Day`, `Week`, `Month`, or `Year`, and `-Consolidation` is `Average` (default) or `Maximum`.

Output: `PSProxmox.Measurement` with `AverageCPUUsage` and `MaximumCPUUsage` (percent), `AverageMemoryUsed` and `MaximumMemoryUsed` (bytes), `NetworkInBytes`, `NetworkOutBytes`, `DiskReadBytes`, and `DiskWriteBytes` (totals over the period), `StartTime`, `EndTime`, and `Samples` with each reading.

```powershell
Get-ProxmoxVM | Measure-ProxmoxVM | Sort-Object AverageCPUUsage -Descending | Select-Object -First 5 VMId, AverageCPUUsage
(Measure-ProxmoxVM -VMId 100 -Timeframe Week).Samples | Export-Csv vm100.csv
```

### Unlock-ProxmoxVM

Removes a lock left behind by a crashed backup, snapshot, or migration, like `qm unlock`. Proxmox only allows this for the `root@pam` user signed in with a password, not its API tokens. See [Locks](containers.md#locks) for details.

### Remove-ProxmoxVM

Deletes a VM and its disks. Prompts for confirmation unless you pass `-Confirm:$false`. The VM must be stopped first.

```powershell
Remove-ProxmoxVM -VMId 101 -Wait
```

---

## VM hard disks

These follow Hyper-V's `Get-`, `Add-`, and `Remove-VMHardDiskDrive` and `Resize-VHD`. Disks are identified by `-ControllerType` and `-ControllerLocation`, for example `SCSI` and `0` for `scsi0`. Disk objects carry these properties, so they can be piped into the other commands.

### Get-ProxmoxVMHardDiskDrive

Lists a VM's hard disks. DVD drives, the cloud-init drive, and EFI and TPM state disks aren't included.

Output: `PSProxmox.VMHardDiskDrive` with `VMId`, `Node`, `Name` (`scsi0`), `ControllerType`, `ControllerLocation`, `Storage`, `Path` (the volume ID), `SizeBytes`, `Format`, `SSD`, `Discard`, and `Connection`.

```powershell
Get-ProxmoxVMHardDiskDrive -VMId 101
```

```text
VMId ControllerType ControllerLocation Size(G) Path
---- -------------- ------------------ ------- ----
 100 SCSI                            0      32 local-data:vm-100-disk-1
```

### Add-ProxmoxVMHardDiskDrive

Creates a disk and attaches it, in the first free slot unless `-ControllerLocation` is given.

| Parameter | Default | Description |
| --- | --- | --- |
| `-Storage` | *required* | Storage to create the disk on. |
| `-SizeBytes` | *required* | Size, for example `64GB`. Must be whole gigabytes. |
| `-ControllerType` | `SCSI` | `SCSI`, `VirtIO`, `SATA`, or `IDE`. |
| `-ControllerLocation` | first free | Slot on the controller. |
| `-Format` | storage default | `Raw`, `Qcow2`, or `Vmdk`. |
| `-SSD` / `-Discard` | | Emulate an SSD / enable TRIM. |
| `-PassThru` | | Return the new disk. |

```powershell
Add-ProxmoxVMHardDiskDrive -VMId 101 -Storage local-lvm -SizeBytes 100GB -Discard -PassThru
```

### Resize-ProxmoxVMHardDiskDrive

Grows a disk to a new total size. Proxmox can't shrink disks, so a smaller size is an error. After growing a disk, extend the partition and file system inside the guest.

```powershell
Resize-ProxmoxVMHardDiskDrive -VMId 101 -ControllerLocation 0 -SizeBytes 100GB -Wait
Get-ProxmoxVMHardDiskDrive -VMId 101 | Where-Object Name -EQ scsi0 | Resize-ProxmoxVMHardDiskDrive -SizeBytes 100GB
```

### Remove-ProxmoxVMHardDiskDrive

Detaches a disk. As in Hyper-V, the data is kept by default: the volume stays on the VM as an unused disk. Add `-DeleteDisk` to delete the volume too. Prompts for confirmation unless you pass `-Confirm:$false`.

```powershell
Remove-ProxmoxVMHardDiskDrive -VMId 101 -ControllerLocation 1 -DeleteDisk
```

---

## VM DVD drives

These follow Hyper-V's `Get-`, `Add-`, `Set-`, and `Remove-VMDvdDrive`. Drives are identified by `-ControllerType` (`IDE` by default, `SATA`, or `SCSI`) and `-ControllerLocation`, for example `IDE` and `2` for `ide2`. `Set-` and `Remove-ProxmoxVMDvdDrive` only act on CD/DVD drives, so a wrong location can't replace a hard disk.

### Get-ProxmoxVMDvdDrive

Output: `PSProxmox.VMDvdDrive` with `VMId`, `Node`, `Name`, `ControllerType`, `ControllerLocation`, `DvdMediaType` (`ISO`, `None`, or `PassThrough` for a host drive), `Path`, and `Connection`. The cloud-init drive isn't included.

```powershell
Get-ProxmoxVMDvdDrive -VMId 101
```

### Add-ProxmoxVMDvdDrive

Adds a drive, empty or with `-Path`, in the first free slot unless `-ControllerLocation` is given. `-PassThru` returns the drive.

```powershell
Add-ProxmoxVMDvdDrive -VMId 101 -Path local:iso/virtio-win.iso
```

### Set-ProxmoxVMDvdDrive

Inserts an ISO with `-Path`, or ejects with `-Path $null`.

```powershell
Set-ProxmoxVMDvdDrive -VMId 101 -ControllerLocation 2 -Path local:iso/virtio-win.iso
Get-ProxmoxVMDvdDrive -VMId 101 | Set-ProxmoxVMDvdDrive -Path $null
```

### Remove-ProxmoxVMDvdDrive

```powershell
Remove-ProxmoxVMDvdDrive -VMId 101 -ControllerLocation 0
```

---

## VM snapshots

These follow Hyper-V's `Checkpoint-VM`, `Get-VMSnapshot`, `Restore-VMSnapshot`, and `Remove-VMSnapshot`.

Snapshots need storage that supports them: LVM-thin, ZFS, Ceph RBD, or qcow2 disks on directory, NFS, or CIFS storage. Thick LVM and raw files on directory storage don't, and Proxmox reports `snapshot feature is not available`.

A snapshot captures the VM's disks and hardware settings. It doesn't capture the VM's notes; inside a snapshot, Proxmox uses the notes field for the snapshot's own notes.

### Checkpoint-ProxmoxVM

| Parameter | Description |
| --- | --- |
| `-SnapshotName` | A letter, then letters, digits, `-`, or `_`, up to 40 characters. Defaults to `snap-<yyyyMMdd>-<HHmmss>`. |
| `-Description` (alias `-Notes`) | Notes for the snapshot. |
| `-IncludeMemory` | Also save a running VM's memory, so restoring returns it to a running state. |
| `-PassThru` | Wait for the snapshot and return it. |
| `-Wait` / `-TimeoutSeconds` | Wait for the snapshot task. |

```powershell
Checkpoint-ProxmoxVM -VMId 101 -SnapshotName before-upgrade -Notes 'Before upgrade' -PassThru
```

### Get-ProxmoxVMSnapshot

Lists a VM's snapshots, oldest first. `-Name` filters by name and supports wildcards.

Output: `PSProxmox.VMSnapshot` with `VMId`, `Node`, `Name`, `CreationTime`, `ParentSnapshotName`, `IncludesMemory`, `Notes`, and `Connection`.

```powershell
Get-ProxmoxVMSnapshot -VMId 101
```

### Restore-ProxmoxVMSnapshot

Rolls the VM back to a snapshot, discarding changes made since. Prompts for confirmation unless you pass `-Confirm:$false`. `-Start` starts the VM afterwards.

```powershell
Get-ProxmoxVMSnapshot -VMId 101 -Name before-upgrade | Restore-ProxmoxVMSnapshot -Wait
```

### Remove-ProxmoxVMSnapshot

Deletes a snapshot without changing the VM's current state.

```powershell
Get-ProxmoxVMSnapshot -VMId 101 | Remove-ProxmoxVMSnapshot -Wait
```

---

## VM network adapters

### Get-ProxmoxVMNetworkAdapter

Returns one `PSProxmox.VMNetworkAdapter` object per `netN` entry in the VM configuration, with `Name`, `Model`, `MacAddress`, `Bridge`, `VlanId`, `Firewall`, `Mtu`, `RateLimitMbps`, `Trunks`, `LinkDown`, and the `Raw` Proxmox string.

```powershell
Get-ProxmoxVMNetworkAdapter -VMId 101
Get-ProxmoxVM | Get-ProxmoxVMNetworkAdapter | Where-Object VlanId -EQ 20
```

### Add-ProxmoxVMNetworkAdapter

Adds a NIC at `-Index` (`net0`–`net31`, default `0`).

| Parameter | Default | Description |
| --- | --- | --- |
| `-Index` | `0` | NIC slot. |
| `-Bridge` | `vmbr0` | Bridge to connect to. |
| `-Model` | `VirtIO` | `VirtIO`, `E1000`, `E1000E`, `RTL8139`, `VMXNET3`. |
| `-VlanId` | | VLAN tag. |
| `-MacAddress` | generated | Fixed MAC address. |
| `-Firewall` | | Enable the Proxmox firewall on this NIC. |
| `-Mtu` | | MTU. |
| `-RateLimitMbps` | | Bandwidth limit in MB/s. |
| `-Trunks` | | Allowed VLAN IDs for a trunk port. |
| `-LinkDown` | | Create the NIC disconnected. |

```powershell
Add-ProxmoxVMNetworkAdapter -VMId 101 -Index 1 -Bridge vmbr1 -VlanId 30
```

### Set-ProxmoxVMNetworkAdapter

Changes the NIC at `-Index`. It takes the same parameters as `Add-ProxmoxVMNetworkAdapter`, and only the settings you pass change: the MAC address and options PSProxmox doesn't manage, such as `queues`, are kept. Use `0` for `-VlanId`, `-Mtu`, or `-RateLimitMbps`, or `@()` for `-Trunks`, to remove that setting.

```powershell
Set-ProxmoxVMNetworkAdapter -VMId 101 -Index 1 -Trunks 10, 20, 30
Set-ProxmoxVMNetworkAdapter -VMId 101 -Index 0 -Firewall
```

### Remove-ProxmoxVMNetworkAdapter

Removes the NIC at `-Index`.

```powershell
Remove-ProxmoxVMNetworkAdapter -VMId 101 -Index 1
```

---

## Guest agent

These use the QEMU guest agent inside a running VM; see [QEMU guest agent](guest-agent.md) to install it.

### Invoke-ProxmoxVMGuestCommand

Runs a program inside the VM and returns `ExitCode`, `Output`, and `Error`, like PowerShell Direct (`Invoke-Command -VMName`). The program runs directly, not through a shell, so pass the program and each argument separately, or call a shell yourself. `-InputData` is sent to the program's standard input; `-TimeoutSeconds` (default 60) limits the wait. Needs `VM.GuestAgent.Unrestricted` on Proxmox VE 9.

```powershell
Invoke-ProxmoxVMGuestCommand -VMId 100 -Command uname, -a
Invoke-ProxmoxVMGuestCommand -VMId 100 -Command sh, -c, 'df -h / && uptime'
Invoke-ProxmoxVMGuestCommand -VMId 101 -Command powershell.exe, -NoProfile, -Command, 'Get-Service W32Time'
```

### Get-ProxmoxVMGuestInfo

Returns the guest's `HostName`, `OperatingSystem`, `OSVersion`, `KernelRelease`, `Architecture`, `AgentVersion`, `FileSystems` (with `SizeBytes`, `UsedBytes`, and `FreeBytes`), and logged-in `Users`.

```powershell
(Get-ProxmoxVMGuestInfo -VMId 100).FileSystems | Where-Object FreeBytes -LT 5GB
```

---

## Backups

These use Proxmox's vzdump backups and work for both VMs and containers.

### Backup-ProxmoxVM

| Parameter | Default | Description |
| --- | --- | --- |
| `-VMId` | *required* | VM or container to back up. Accepted from the pipeline. |
| `-Storage` | node default | Backup storage, for example `local`. |
| `-Mode` | `Snapshot` | `Snapshot` backs up a running guest live, `Suspend` pauses it briefly, and `Stop` shuts it down for the backup and starts it again. |
| `-Compression` | `Zstd` | `Zstd`, `Gzip`, `Lzo`, or `None`. |
| `-Notes` | | Notes. Proxmox replaces `{{guestname}}`, `{{node}}`, `{{vmid}}`, and `{{cluster}}`. |
| `-Protected` | | Protect the backup from deletion and pruning. |
| `-PassThru` | | Wait and return the backup. |

```powershell
Get-ProxmoxVM web* | Backup-ProxmoxVM -Storage local -Notes '{{guestname}} before upgrade' -Wait
```

### Get-ProxmoxBackup

Lists backups on the node, newest first. Without `-Storage`, every active storage that holds backups is searched. `-VMId` filters by guest and is accepted from the pipeline.

Output: `PSProxmox.Backup` with `VolumeId`, `VMId`, `GuestType` (`VM` or `Container`), `Storage`, `Node`, `Format`, `SizeBytes`, `CreationTime`, `Notes`, `Protected`, and `Connection`.

```powershell
Get-ProxmoxVM web01 | Get-ProxmoxBackup | Select-Object -First 1
```

### Restore-ProxmoxBackup

Restores a backup as a new guest, or over the original with `-Force`. Whether it's a VM or container is read from the volume ID. Prompts for confirmation unless you pass `-Confirm:$false`.

| Parameter | Description |
| --- | --- |
| `-VolumeId` | Backup to restore. Accepted from `Get-ProxmoxBackup` output. |
| `-VMId` (alias `-NewVMId`) | ID to restore to. Defaults to the original ID. |
| `-Storage` | Storage for the restored disks. |
| `-Force` | Replace an existing guest with the same ID. |
| `-Unique` | Give the restored guest new MAC addresses, for when the original still exists. |
| `-Start` | Start the guest afterwards. |

```powershell
Get-ProxmoxBackup -VMId 101 | Select-Object -First 1 | Restore-ProxmoxBackup -VMId 9101 -Unique -Wait
```

### Remove-ProxmoxBackup

Deletes a backup. Protected backups can't be deleted. Prompts for confirmation unless you pass `-Confirm:$false`.

```powershell
Get-ProxmoxBackup -VMId 101 | Select-Object -Skip 3 | Remove-ProxmoxBackup    # keep the newest three
```

### Invoke-ProxmoxBackupPrune

Deletes old backups on a storage by retention rules: `-KeepLast`, `-KeepHourly`, `-KeepDaily`, `-KeepWeekly`, `-KeepMonthly`, `-KeepYearly`, or `-KeepAll`. Without them, the storage's own retention settings apply. `-VMId` and `-GuestType` narrow it down. Protected backups are never deleted. `-WhatIf` lists each backup with `Keep`, `Remove`, or `Protected`. Needs `Datastore.Allocate` on the storage, even for `-WhatIf`.

```powershell
Invoke-ProxmoxBackupPrune -Storage local -VMId 101 -KeepLast 3 -WhatIf
```

### Get-, New-, Set-, and Remove-ProxmoxBackupJob

Scheduled backup jobs, as under **Datacenter → Backup** in the web UI. A job backs up chosen guests (`-VMId`), all guests (`-All`, with `-ExcludeVMId`), or a pool (`-Pool`) on a `-Schedule` given as a calendar event such as `daily`, `sun 01:00`, or `mon..fri 22:00`, and prunes old backups by the `-Keep*` rules. `Set-ProxmoxBackupJob` changes only what you pass, except that any `-Keep*` setting replaces the job's retention as a whole. Removing a job keeps its backups.

Output: `PSProxmox.BackupJob` with `Id`, `Enabled`, `Schedule`, `NextRun`, `Storage`, `AllGuests`, `VMIds`, `ExcludeVMIds`, `Pool`, `Node`, `Mode`, `Compression`, `Notes`, the `Keep*` settings, and `Comment`.

Creating and changing jobs needs `Sys.Modify`, which only `Administrator` has. Listing them needs `Sys.Audit`.

```powershell
New-ProxmoxBackupJob -Schedule '02:00' -Storage local -All -KeepDaily 7 -KeepWeekly 4 -PassThru
Get-ProxmoxBackupJob | Set-ProxmoxBackupJob -Enabled $false
```

---

## Containers

LXC containers have their own page: [containers.md](containers.md). It covers `Get-`, `New-`, `Set-`, `Start-`, `Stop-`, `Restart-`, `Remove-`, `Connect-`, `Measure-`, `Move-`, `Copy-`, and `Unlock-ProxmoxContainer`; container snapshots, network adapters, mount points, and disks; storage moves; templates; and `Get-`/`Save-ProxmoxContainerTemplate`. Container objects use `VMId`, because Proxmox numbers VMs and containers from the same range.

## Users, API tokens, and permissions

Creating and changing users, tokens, and permissions needs `User.Modify` and `Permissions.Modify`, for example from the `Administrator` role. Listing them needs `Sys.Audit`.

### Get-ProxmoxUser, New-ProxmoxUser, Remove-ProxmoxUser

`Get-ProxmoxUser` lists users with realm, `Enabled`, `Expires`, contact details, `Groups`, and `Tokens`; `-UserId` supports wildcards. `New-ProxmoxUser` creates a user, with `-Password` for the `pve` realm, `-Group`, `-Expires`, and `-Disabled`. `Remove-ProxmoxUser` deletes a user and its tokens, after confirmation.

```powershell
New-ProxmoxUser automation@pve -Comment 'Automation account'
```

### Set-ProxmoxUser

Changes only what you pass: `-Enabled`, `-Password`, `-Email`, `-FirstName`, `-LastName`, `-Comment`, `-Group` (replaces the user's groups), `-Expires`, or `-NeverExpires`. Empty strings clear text fields.

```powershell
Set-ProxmoxUser automation@pve -Enabled $false
```

### Get-ProxmoxGroup, New-ProxmoxGroup, Remove-ProxmoxGroup, Add-ProxmoxGroupMember, Remove-ProxmoxGroupMember

Groups collect users so permissions can be granted once. `Add-` and `Remove-ProxmoxGroupMember` work like `Add-` and `Remove-LocalGroupMember`, keeping each user's other groups.

```powershell
New-ProxmoxGroup helpdesk
Get-ProxmoxUser '*@pve' | Add-ProxmoxGroupMember -Group helpdesk
Grant-ProxmoxPermission -Principal helpdesk -Role PVEVMUser -Path /vms
```

### Get-ProxmoxApiToken, New-ProxmoxApiToken, Remove-ProxmoxApiToken

`New-ProxmoxApiToken` creates a token and returns its secret as a `SecureString`; Proxmox only reveals it once. `-SaveAs` stores the token in your SecretManagement vault together with the current connection's server, port, default node, and certificate setting, ready for `Connect-ProxmoxServer -CredentialName`.

A token with privilege separation, the default, has no permissions until you grant some. `-PrivilegeSeparation $false` gives it all of its user's permissions instead.

```powershell
New-ProxmoxApiToken automation@pve deploy -SaveAs lab-deploy |
    Grant-ProxmoxPermission -Role PVEVMAdmin, PVEDatastoreUser, PVESDNUser
Connect-ProxmoxServer -CredentialName lab-deploy
```

### Get-ProxmoxRole

Lists roles, whether each is built in, and its privileges.

```powershell
(Get-ProxmoxRole PVEVMAdmin).Privileges
```

### Get-ProxmoxPermission, Grant-ProxmoxPermission, Revoke-ProxmoxPermission

Permissions grant roles to principals on a path such as `/`, `/vms/101`, or `/storage/local`. Principals are detected from their names: `user@realm` is a user, `user@realm!token` an API token, and anything without `@` a group. Grants apply to everything below the path unless you pass `-NoPropagate`.

```text
Path Principal               PrincipalType Role             Propagate
---- ---------               ------------- ----             ---------
/    root@pam!github-copilot Token         PVEAuditor       True
/    root@pam!github-copilot Token         PVEVMAdmin       True
```

```powershell
Grant-ProxmoxPermission -Principal 'automation@pve!deploy' -Role PVEVMAdmin -Path /
Get-ProxmoxPermission -Principal 'automation@pve!deploy' | Revoke-ProxmoxPermission
```

---

## Tasks

Most Proxmox operations that change state run as background tasks and return a UPID, for example `UPID:pve01:0001A2B3:...:qmstart:101:root@pam:`. Task commands read the node from the UPID, so `-Node` is rarely needed.

### Get-ProxmoxTask

Lists recent tasks on a node, newest first, or gets one task with `-UPID`.

| Parameter | Description |
| --- | --- |
| `-VMId` | Only tasks for this VM or container. |
| `-Type` | Only tasks of this type, for example `qmstart`, `vzdump`, or `qmigrate`. |
| `-Failed` | Only failed tasks. |
| `-Running` | Only running tasks. |
| `-Since` | Only tasks started at or after this time. |
| `-Limit` | Maximum number of tasks. Defaults to 50. |

Output: `PSProxmox.Task` with `UPID`, `Node`, `Type`, `VMId`, `User`, `Status` (`Running`, `OK`, `Warning`, or `Failed`), `ExitStatus`, `StartTime`, `EndTime`, and `Duration`.

```text
StartTime           Type       VMId User     Status Duration
---------           ----       ---- ----     ------ --------
28/12/2026 19:22:03 qmdestroy   102 root@pam OK     00:00:01
28/12/2026 19:22:02 qmtemplate  102 root@pam OK     00:00:01
```

```powershell
Get-ProxmoxTask -VMId 101 -Failed
Get-ProxmoxTask -Type vzdump -Since (Get-Date).AddDays(-1)
```

### Wait-ProxmoxTask

Polls a task every `-PollIntervalSeconds` (default `2`) until it stops. Returns the final status if it succeeded or finished with warnings, which are shown with `Write-Warning`. Throws if it failed or exceeded `-TimeoutSeconds` (default `600`). Every command's `-Wait` parameter works the same way.

```powershell
$upid = Start-ProxmoxVM -VMId 101
Wait-ProxmoxTask -UPID $upid
```

### Stop-ProxmoxTask

Stops a running task.

```powershell
Get-ProxmoxTask -Running -Type vzdump | Stop-ProxmoxTask
```
