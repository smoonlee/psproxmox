# Containers

This page covers every PSProxmox command for LXC containers: creating and changing them, power, snapshots, network adapters, mount points and disks, migration, cloning, templates, and locks. For the other areas, see the [command reference](commands.md).

Containers share an operating system kernel with the Proxmox node, so they start in seconds and use less memory than VMs, but they can only run Linux. Container objects use `VMId`, because Proxmox numbers VMs and containers from the same range. Every command that works on one container takes `-VMId`, `-Node`, and `-Connection` from the pipeline by property name, so you can pipe the output of `Get-ProxmoxContainer` (or most other container commands) into the next command.

- [Creating and managing containers](#creating-and-managing-containers): `Get-ProxmoxContainer`, `New-ProxmoxContainer`, `Set-ProxmoxContainer`, `Start-ProxmoxContainer`, `Stop-ProxmoxContainer`, `Restart-ProxmoxContainer`, `Remove-ProxmoxContainer`, `Connect-ProxmoxContainer`, `Measure-ProxmoxContainer`
- [Container templates](#container-templates): `Get-ProxmoxContainerTemplate`, `Save-ProxmoxContainerTemplate`, `ConvertTo-ProxmoxContainerTemplate`, `Copy-ProxmoxContainer`
- [Container snapshots](#container-snapshots): `Checkpoint-ProxmoxContainer`, `Get-ProxmoxContainerSnapshot`, `Restore-ProxmoxContainerSnapshot`, `Remove-ProxmoxContainerSnapshot`
- [Container network adapters](#container-network-adapters): `Get-ProxmoxContainerNetworkAdapter`, `Add-ProxmoxContainerNetworkAdapter`, `Set-ProxmoxContainerNetworkAdapter`, `Remove-ProxmoxContainerNetworkAdapter`
- [Container mount points and disks](#container-mount-points-and-disks): `Get-ProxmoxContainerMountPoint`, `Add-ProxmoxContainerMountPoint`, `Remove-ProxmoxContainerMountPoint`, `Resize-ProxmoxContainerDisk`
- [Moving containers](#moving-containers): `Move-ProxmoxContainer`, `Move-ProxmoxContainerStorage`
- [Locks](#locks): `Unlock-ProxmoxContainer`, `Unlock-ProxmoxVM`
- [Privileges](#privileges)

Containers are also backed up and restored with `Backup-ProxmoxVM`, `Get-ProxmoxBackup`, and `Restore-ProxmoxBackup`; see [Backups](commands.md#backups). `Get-ProxmoxTask`, `Wait-ProxmoxTask`, and `Stop-ProxmoxTask` work for container tasks too.

## A quick tour

```powershell
# Download a template and create a container from it
$template = Get-ProxmoxContainerTemplate -Available -Name 'debian-12-standard*' | Save-ProxmoxContainerTemplate -PassThru
$ct = New-ProxmoxContainer -Name web01 -Template $template.VolumeId -Storage local-lvm -Password (Read-Host -AsSecureString) -Wait

# Give it a data volume and a second network adapter, then start it
Add-ProxmoxContainerMountPoint -VMId $ct.VMId -Storage local-lvm -SizeBytes 32GB -MountPath /srv/data -Backup
Add-ProxmoxContainerNetworkAdapter -VMId $ct.VMId -Bridge vmbr1 -VlanId 30
Start-ProxmoxContainer -VMId $ct.VMId -Wait

# Snapshot before an upgrade, and roll back if it goes wrong
Checkpoint-ProxmoxContainer -VMId $ct.VMId -SnapshotName before-upgrade -Wait
Restore-ProxmoxContainerSnapshot -VMId $ct.VMId -Name before-upgrade -Start -Wait
```

---

## Creating and managing containers

### Get-ProxmoxContainer

Gets containers by `-Name` (host name, wildcards) or `-VMId`, optionally on one `-Node`. Running containers report their IP addresses directly; no guest agent is needed.

| Parameter | Description |
| --- | --- |
| `-Name` | Host names. Supports wildcards. An exact name that matches nothing writes an error. Positional. |
| `-VMId` | Container IDs. Accepted from the pipeline. |
| `-Node` | Only containers on this node. |

Output: `PSProxmox.Container` with `Name`, `VMId`, `Node`, `State`, `CPUUsage`, `ProcessorCount`, `MemoryAssigned`, `MemoryStartup`, `SwapBytes`, `Uptime`, `AutomaticStartAction`, `Notes`, `Tags`, `OperatingSystem`, `Unprivileged`, `IsTemplate`, `Lock`, `RootDiskStorage`, `RootDiskSizeBytes`, `IPAddresses`, `NetworkAdapters`, `Configuration`, and `Connection`. The default table matches `Get-ProxmoxVM`.

```powershell
Get-ProxmoxContainer
Get-ProxmoxContainer db* | Stop-ProxmoxContainer -Shutdown -Wait
```

### New-ProxmoxContainer

Creates a container from a template. Like the Proxmox web UI, containers are unprivileged with nesting enabled by default, and `eth0` uses DHCP.

| Parameter | Default | Description |
| --- | --- | --- |
| `-VMId` | next free ID | ID for the new container. |
| `-Name` | *required* | Host name. |
| `-Template` (alias `-OSTemplate`) | *required* | Template volume ID from `Get-ProxmoxContainerTemplate`. |
| `-Storage` | *required* | Storage for the root disk. |
| `-DiskSizeBytes` | `8GB` | Root disk size, whole gigabytes. |
| `-ProcessorCount` | `1` | CPU cores. |
| `-MemoryStartupBytes`, `-SwapBytes` | `512MB` each | Memory and swap. |
| `-Password`, `-SshPublicKey` | | Root password and SSH keys. |
| `-Bridge` (alias `-SwitchName`), `-VlanId`, `-MacAddress`, `-Firewall` | `vmbr0` | `eth0` network settings. |
| `-IPAddress`, `-Gateway` | `dhcp` | `dhcp`, `manual`, or a CIDR address. |
| `-NameServer`, `-SearchDomain` | | DNS. |
| `-Privileged` | | Create a privileged container. |
| `-Nesting` | on for unprivileged | `-Nesting:$false` turns it off. |
| `-Description` (alias `-Notes`), `-Tag` | | Notes and tags. |
| `-Start`, `-Wait`, `-TimeoutSeconds` | `600` | Start after creating; wait for the task. |

Output: `PSProxmox.ContainerCreateResult` with `VMId`, `Name`, `Node`, `UPID`, `Connection`, and `Task` when `-Wait` is used. It can be piped to `Get-ProxmoxContainer` or `Start-ProxmoxContainer`.

```powershell
$template = Get-ProxmoxContainerTemplate -Name 'debian-12-standard*'
New-ProxmoxContainer -Name ct01 -Template $template.VolumeId -Storage local-lvm -Password (Read-Host -AsSecureString) -Start -Wait
```

### Set-ProxmoxContainer

Changes `-ProcessorCount`, `-MemoryStartupBytes`, `-SwapBytes`, `-NewName`, `-Notes` (alias `-Description`), `-AutomaticStartAction` (`Start` or `Nothing`), and `-Tag`. Only the settings you pass change; an empty `-Notes` or `-Tag @()` clears them. `-PassThru` returns the container. CPU and memory changes apply to a running container straight away.

```powershell
Set-ProxmoxContainer -VMId 200 -ProcessorCount 2 -MemoryStartupBytes 2GB -PassThru
```

Network adapters and disks have their own commands, below.

### Start-, Stop-, Restart-, and Remove-ProxmoxContainer

Power commands, like their VM equivalents. All of them take `-Wait` and `-TimeoutSeconds` (default 600) and otherwise return the task ID.

| Command | Description |
| --- | --- |
| `Start-ProxmoxContainer` | Starts a container. |
| `Stop-ProxmoxContainer` | Stops a container immediately, like pulling the plug. `-Shutdown` asks it to shut down cleanly instead. |
| `Restart-ProxmoxContainer` | Reboots a running container cleanly. |
| `Remove-ProxmoxContainer` | Deletes a stopped container and its volumes, after confirmation. |

```powershell
Get-ProxmoxContainer test-* | Stop-ProxmoxContainer -Shutdown -Wait
Remove-ProxmoxContainer -VMId 205 -Confirm:$false -Wait
```

---

### Connect-ProxmoxContainer

Opens the container's console in your default browser. It's the same page the web UI opens, so the browser must be signed in to the Proxmox web UI; API tokens don't sign the browser in. `-Viewer` chooses `XtermJs` (default) or `NoVnc`. `-PassThru -WhatIf` returns the URL without opening it.

```powershell
Get-ProxmoxContainer web01 | Connect-ProxmoxContainer
```

### Measure-ProxmoxContainer

Summarizes a container's usage over a period, like Hyper-V's `Measure-VM`, and returns the same `PSProxmox.Measurement` objects as [`Measure-ProxmoxVM`](commands.md#measure-proxmoxvm). `-Timeframe` is `Hour` (default), `Day`, `Week`, `Month`, or `Year`, and `-Consolidation` is `Average` (default) or `Maximum`.

```powershell
Get-ProxmoxContainer | Measure-ProxmoxContainer -Timeframe Day
```

## Container templates

Proxmox uses "template" for two different things:

- **OS templates** are archives such as `debian-12-standard_12.7-1_amd64.tar.zst` that `New-ProxmoxContainer` unpacks into a new container. Find and download them with `Get-ProxmoxContainerTemplate` and `Save-ProxmoxContainerTemplate`.
- **Container templates** are your own containers, converted with `ConvertTo-ProxmoxContainerTemplate`, that `Copy-ProxmoxContainer` clones. Use these for a "golden image" with your packages and settings already in place.

### Get-ProxmoxContainerTemplate and Save-ProxmoxContainerTemplate

`Get-ProxmoxContainerTemplate` lists OS templates downloaded to the node's storage, optionally on one `-Storage`. With `-Available`, it lists the catalog Proxmox can download from. `-Name` supports wildcards. `Save-ProxmoxContainerTemplate` downloads a catalog template to `-Storage` (default `local`); `-PassThru` waits and returns the downloaded template.

```text
Name                                     OperatingSystem Storage Size(M) Description
----                                     --------------- ------- ------- -----------
debian-12-standard_12.12-1_amd64.tar.zst debian-12                       Debian 12 Bookworm (standard)
```

```powershell
Get-ProxmoxContainerTemplate -Available -Name 'debian-12-standard*' | Save-ProxmoxContainerTemplate -PassThru
```

### ConvertTo-ProxmoxContainerTemplate

Turns a stopped container into a container template. This can't be undone, so it asks for confirmation unless you pass `-Confirm:$false`. `-Wait` and `-TimeoutSeconds` are accepted; Proxmox normally converts the container straight away and returns nothing.

```powershell
Stop-ProxmoxContainer -VMId 9000 -Shutdown -Wait
ConvertTo-ProxmoxContainerTemplate -VMId 9000
```

### Copy-ProxmoxContainer

Clones a container or container template.

| Parameter | Default | Description |
| --- | --- | --- |
| `-VMId` | *required* | Container or template to clone. Accepted from the pipeline. |
| `-Name` | *required* | Host name of the new container. |
| `-NewVMId` | next free ID | ID for the new container. Refused if it's already in use. |
| `-FullClone` | | Make a full copy of a template instead of a linked clone. |
| `-Storage` | source storage | Storage for the new container's volumes. Implies `-FullClone`. |
| `-DestinationNode` | source node | Node to create the clone on. Only possible when the source is on shared storage. |
| `-Description` (alias `-Notes`) | | Notes for the new container. |
| `-Wait` / `-TimeoutSeconds` | `1800` | Wait for the clone task. |

Clones of normal containers are always full copies. Clones of templates are linked clones by default: they are created almost instantly and share the template's volumes, so the template can't be deleted while linked clones exist. Linked clones need storage that supports them, such as LVM-thin, ZFS, or Ceph.

Output: `PSProxmox.ContainerCreateResult`, the same object `New-ProxmoxContainer` returns, with `VMId` (the new ID), `Name`, `Node`, `SourceVMId`, `UPID`, `Connection`, and `Task` with `-Wait`.

```powershell
Copy-ProxmoxContainer -VMId 9000 -Name web03 -Wait | Start-ProxmoxContainer
Copy-ProxmoxContainer -VMId 200 -Name ct01-test -Storage local-zfs -Wait
```

---

## Container snapshots

These follow Hyper-V's `Checkpoint-VM`, `Get-VMSnapshot`, `Restore-VMSnapshot`, and `Remove-VMSnapshot`, and the matching [VM snapshot commands](commands.md#vm-snapshots).

Snapshots need storage that supports them for every volume: LVM-thin, ZFS, or Ceph RBD. Directory storage (raw files) and thick LVM don't, and Proxmox reports `snapshot feature is not available`. Bind mounts are not part of a snapshot. Containers have no memory state to save, so there is no `-IncludeMemory`.

### Checkpoint-ProxmoxContainer

| Parameter | Description |
| --- | --- |
| `-SnapshotName` | A letter, then letters, digits, `-`, or `_`, up to 40 characters. Defaults to `snap-<yyyyMMdd>-<HHmmss>`. |
| `-Description` (alias `-Notes`) | Notes for the snapshot. |
| `-PassThru` | Wait for the snapshot and return it. |
| `-Wait` / `-TimeoutSeconds` | Wait for the snapshot task (default 600 seconds). |

```powershell
Checkpoint-ProxmoxContainer -VMId 200 -SnapshotName before-upgrade -Notes 'Before upgrade' -PassThru
```

### Get-ProxmoxContainerSnapshot

Lists a container's snapshots, oldest first. `-Name` filters by name and supports wildcards; an exact name that doesn't exist writes an error.

Output: `PSProxmox.ContainerSnapshot` with `VMId`, `Node`, `Name`, `CreationTime`, `ParentSnapshotName`, `Notes`, and `Connection`.

```powershell
Get-ProxmoxContainerSnapshot -VMId 200
```

```text
VMId Name           CreationTime        ParentSnapshotName Notes
---- ----           ------------        ------------------ -----
 200 clean          27/12/2026 09:12:40                    Fresh install
 200 before-upgrade 28/12/2026 18:03:11 clean              Before upgrade
```

### Restore-ProxmoxContainerSnapshot

Rolls the container back to a snapshot, discarding changes made since. A running container is stopped first; `-Start` starts it again afterwards. Asks for confirmation unless you pass `-Confirm:$false`. Takes `-Wait` and `-TimeoutSeconds`.

```powershell
Get-ProxmoxContainerSnapshot -VMId 200 -Name before-upgrade | Restore-ProxmoxContainerSnapshot -Start -Wait
```

### Remove-ProxmoxContainerSnapshot

Deletes a snapshot without changing the container's current state. Takes `-Wait` and `-TimeoutSeconds`.

```powershell
Get-ProxmoxContainerSnapshot -VMId 200 | Remove-ProxmoxContainerSnapshot -Wait
```

---

## Container network adapters

A container can have up to 32 network adapters, `net0` to `net31`. Each has an interface name inside the container (`eth0`, ...) and its own IP settings, which Proxmox writes into the container's network configuration; no cloud-init is involved. Changes apply to a running container straight away.

### Get-ProxmoxContainerNetworkAdapter

Output: one `PSProxmox.ContainerNetworkAdapter` per adapter, in slot order, with `Name` (`net0`), `Index`, `InterfaceName`, `MacAddress`, `Bridge`, `VlanId`, `IPAddress`, `Gateway`, `IPv6Address`, `IPv6Gateway`, `Firewall`, `Mtu`, `RateLimitMbps`, `LinkDown`, `IPAddresses`, `VMId`, `Node`, `Connection`, and the `Raw` Proxmox string. `IPAddresses` (the addresses the container reports) is only filled in on the adapters in `Get-ProxmoxContainer`'s `NetworkAdapters` property.

```powershell
Get-ProxmoxContainerNetworkAdapter -VMId 200
Get-ProxmoxContainer | Get-ProxmoxContainerNetworkAdapter | Where-Object VlanId -EQ 20
```

```text
VMId Name InterfaceName Bridge VlanId MacAddress        IPAddress    Gateway  Firewall
---- ---- ------------- ------ ------ ----------        ---------    -------  --------
 200 net0 eth0          vmbr0         BC:24:11:00:00:20 dhcp                  True
 200 net1 eth1          vmbr1      30 BC:24:11:00:00:21 10.0.30.5/24 10.0.30.1 False
```

### Add-ProxmoxContainerNetworkAdapter

| Parameter | Default | Description |
| --- | --- | --- |
| `-Index` | first free slot | Slot, 0–31. Refused if already in use. |
| `-InterfaceName` | `eth<Index>` | Interface name inside the container. Refused if another adapter uses it. |
| `-Bridge` (alias `-SwitchName`) | `vmbr0` | Bridge to connect to. |
| `-IPAddress` | `dhcp` | `dhcp`, `manual`, or a CIDR address such as `10.0.0.5/24`. |
| `-Gateway` | | IPv4 gateway for a static address. |
| `-IPv6Address` | | `auto` (SLAAC), `dhcp`, `manual`, or a CIDR address. |
| `-IPv6Gateway` | | IPv6 gateway for a static address. |
| `-VlanId` | | VLAN tag, 1–4094. |
| `-MacAddress` | generated | Fixed MAC address. |
| `-Firewall` | | Enable the Proxmox firewall on this adapter. |
| `-Mtu` | bridge MTU | MTU. |
| `-RateLimitMbps` | | Bandwidth limit in MB/s. |
| `-PassThru` | | Return the new adapter. |

```powershell
Add-ProxmoxContainerNetworkAdapter -VMId 200 -Bridge vmbr1 -VlanId 30
Add-ProxmoxContainerNetworkAdapter -VMId 200 -Index 2 -IPAddress 192.168.50.10/24 -Gateway 192.168.50.1 -PassThru
```

### Set-ProxmoxContainerNetworkAdapter

Changes the adapter at `-Index` (accepted from the pipeline). It takes the same settings as `Add-ProxmoxContainerNetworkAdapter`, but **only the settings you pass change**: the command reads the current adapter and merges your changes into it, so the MAC address and any other settings are kept unless you specify them. This differs from `Set-ProxmoxVMNetworkAdapter`, which replaces the whole VM network card.

- Use `0` for `-VlanId`, `-Mtu`, or `-RateLimitMbps`, `-Firewall:$false`, or an empty string for `-Gateway`, `-IPv6Address`, or `-IPv6Gateway` to remove a setting.
- Switching `-IPAddress` to `dhcp` or `manual` also removes the IPv4 gateway unless you pass `-Gateway`; the same applies to `-IPv6Address` and `-IPv6Gateway`.
- If nothing would change, no request is sent. `-PassThru` returns the adapter.

```powershell
Set-ProxmoxContainerNetworkAdapter -VMId 200 -Index 0 -VlanId 20
Get-ProxmoxContainerNetworkAdapter -VMId 200 | Where-Object InterfaceName -EQ eth1 | Set-ProxmoxContainerNetworkAdapter -IPAddress dhcp
```

### Remove-ProxmoxContainerNetworkAdapter

Removes the adapter at `-Index` (accepted from the pipeline). Errors if the slot is empty.

```powershell
Remove-ProxmoxContainerNetworkAdapter -VMId 200 -Index 1
```

---

## Container mount points and disks

A container has a root disk, `rootfs`, mounted at `/`, and up to 256 extra mount points, `mp0` to `mp255`. A mount point is either a volume on a Proxmox storage, or a bind mount of a directory or device on the node (`IsBindMount`). PSProxmox creates volume mount points; bind mounts can be listed and removed. Mount points are added to a running container straight away.

Backups made with `Backup-ProxmoxVM` always include the root disk, but only include other mount points that have `Backup` set.

### Get-ProxmoxContainerMountPoint

Output: `PSProxmox.ContainerMountPoint`, root disk first, then mount points in slot order, with `Name` (`rootfs`, `mp0`, ...), `Index` (empty for `rootfs`), `MountPath` (`/` for `rootfs`), `Storage`, `Volume`, `SizeBytes`, `Backup`, `ReadOnly`, `IsBindMount`, `VMId`, `Node`, `Connection`, and the `Raw` Proxmox string.

```powershell
Get-ProxmoxContainerMountPoint -VMId 200
```

```text
VMId Name   MountPath Size(G) Backup ReadOnly Volume
---- ----   --------- ------- ------ -------- ------
 200 rootfs /               8 True   False    local-lvm:vm-200-disk-0
 200 mp0    /srv/data      32 True   False    local-lvm:vm-200-disk-1
 200 mp1    /share            False  True     /tank/share
```

### Add-ProxmoxContainerMountPoint

Creates a new volume and mounts it in the container.

| Parameter | Default | Description |
| --- | --- | --- |
| `-Storage` | *required* | Storage for the new volume. |
| `-SizeBytes` | *required* | Size, whole gigabytes, for example `32GB`. |
| `-MountPath` | *required* | Absolute path inside the container, for example `/srv/data`. Refused if another mount point uses it. |
| `-Index` | first free slot | Slot, 0–255. Refused if already in use. |
| `-Backup` | | Include the volume in backups. |
| `-ReadOnly` | | Mount read-only. |
| `-PassThru` | | Return the new mount point. |

```powershell
Add-ProxmoxContainerMountPoint -VMId 200 -Storage local-lvm -SizeBytes 32GB -MountPath /srv/data -Backup -PassThru
```

### Remove-ProxmoxContainerMountPoint

Removes the mount point at `-Index` (accepted from the pipeline). By default its volume is kept and shown as an unused disk on the container, like Hyper-V's `Remove-VMHardDiskDrive`. `-DeleteDisk` also deletes the volume and its data. Bind mounts are only unmounted; nothing on the node is deleted. The root disk can't be removed: piping `rootfs` in writes an error. Asks for confirmation unless you pass `-Confirm:$false`.

```powershell
Remove-ProxmoxContainerMountPoint -VMId 200 -Index 1 -DeleteDisk
```

### Resize-ProxmoxContainerDisk

Grows `rootfs` (the default) or a mount point given with `-Disk` (`mp0`, ...) to `-SizeBytes`, the new total size in whole megabytes. Proxmox grows the file system too, so nothing needs to be done inside the container, and it works while the container runs. Volumes can't be shrunk; a smaller size is refused, and the same size does nothing. Bind mounts can't be resized. A mount point piped in from `Get-ProxmoxContainerMountPoint` is resized; a container piped in has its root disk resized. Takes `-Wait` and `-TimeoutSeconds`.

```powershell
Resize-ProxmoxContainerDisk -VMId 200 -SizeBytes 32GB
Resize-ProxmoxContainerDisk -VMId 200 -Disk mp0 -SizeBytes 100GB -Wait
```

---

## Moving containers

### Move-ProxmoxContainer

Migrates a container to another node, similar to Hyper-V's `Move-VM`.

| Parameter | Default | Description |
| --- | --- | --- |
| `-DestinationNode` (alias `-DestinationHost`) | *required* | Node to move to. Refused if it's the node the container is on. |
| `-DestinationStorage` | same storage names | Storage on the destination for the container's volumes. |
| `-Wait` / `-TimeoutSeconds` | `3600` | Wait for the migration. |

Containers can't be live-migrated. **A running container is moved in restart mode**: Proxmox shuts it down, moves it, and starts it on the destination, so expect a short outage. Stopped containers are moved offline. Volumes on local storage are copied; volumes on shared storage stay where they are. Bind mounts and device mounts usually prevent migration, because the host paths don't move with the container.

```powershell
Move-ProxmoxContainer -VMId 200 -DestinationNode pve02 -Wait
Get-ProxmoxContainer -Node pve01 | Move-ProxmoxContainer -DestinationNode pve02 -DestinationStorage local-zfs -Wait
```

### Move-ProxmoxContainerStorage

Moves a container's volumes to another storage on the same node, similar to Hyper-V's `Move-VMStorage`.

| Parameter | Default | Description |
| --- | --- | --- |
| `-DestinationStorage` | *required* | Storage to move to. |
| `-Disk` | all volumes | One volume: `rootfs` or `mp0`, ... |
| `-KeepSource` | | Keep the source volumes as unused disks instead of deleting them. |
| `-Wait` / `-TimeoutSeconds` | `3600` per move | Wait for the move. |

Volumes already on the destination and bind mounts are skipped. **The container must be stopped**; Proxmox can't move the volumes of a running container. When several volumes are moved, each move is waited for before the next starts, because Proxmox locks the container during a move. Proxmox refuses to delete a source volume that has snapshots, so remove the snapshots first or use `-KeepSource`.

```powershell
Stop-ProxmoxContainer -VMId 200 -Shutdown -Wait
Move-ProxmoxContainerStorage -VMId 200 -DestinationStorage local-zfs -Wait
Start-ProxmoxContainer -VMId 200
```

---

## Locks

Proxmox locks a guest while a backup, snapshot, migration, clone, or similar task works on it, and refuses most changes until the lock is gone. The `Lock` property of `Get-ProxmoxVM` and `Get-ProxmoxContainer` shows it. If a task crashed or a node rebooted at the wrong moment, the lock can stay behind.

Before you remove a lock, make sure no task is still working on the guest, for example with `Get-ProxmoxTask -VMId 200 -Running`. Removing a lock while a task still runs can leave the guest's configuration or volumes inconsistent.

Both commands read the current lock first and do nothing (with a verbose message) if there is none. They ask for confirmation if `$ConfirmPreference` is `Medium` or lower, or with `-Confirm`.

### Unlock-ProxmoxVM

Removes a VM's lock, like `qm unlock` on the node. Proxmox only allows this for the `root@pam` user, because it uses the `skiplock` option. Proxmox treats an API token as a separate user, so it normally refuses this even for `root@pam`'s tokens; connect with `root@pam`'s password instead.

```powershell
if (-not (Get-ProxmoxTask -VMId 101 -Running)) {
    Unlock-ProxmoxVM -VMId 101
}
```

### Unlock-ProxmoxContainer

Asks Proxmox to remove a container's lock. **Current Proxmox versions don't allow this through the API**: the container configuration API has no `skiplock` option and refuses changes to a locked container. When Proxmox refuses, the command fails with a message that tells you to run `pct unlock <VMId>` as root on the node instead, for example in the node's shell in the web UI.

```powershell
Unlock-ProxmoxContainer -VMId 200
```

---

## Privileges

All privileges are checked on `/vms/<VMId>` unless noted. See [permissions.md](permissions.md) for roles that contain them.

| Commands | Privileges |
| --- | --- |
| `Get-ProxmoxContainer`, `Get-ProxmoxContainerSnapshot`, `Get-ProxmoxContainerNetworkAdapter`, `Get-ProxmoxContainerMountPoint` | `VM.Audit` |
| `New-ProxmoxContainer` | `VM.Allocate`, `Datastore.AllocateSpace` on the storage, `Datastore.Audit` or `Datastore.AllocateSpace` on the template's storage, `SDN.Use` on the bridge |
| `Set-ProxmoxContainer` | `VM.Config.CPU`, `VM.Config.Memory`, `VM.Config.Options` for the settings changed |
| `Start-`, `Stop-`, `Restart-ProxmoxContainer` | `VM.PowerMgmt` |
| `Remove-ProxmoxContainer` | `VM.Allocate` |
| `Get-ProxmoxContainerTemplate` | `Datastore.Audit` on the storage |
| `Save-ProxmoxContainerTemplate` | `Datastore.AllocateTemplate` on the storage |
| `ConvertTo-ProxmoxContainerTemplate` | `VM.Allocate` |
| `Copy-ProxmoxContainer` | `VM.Clone` on the source, `VM.Allocate` on the new ID, `Datastore.AllocateSpace` on the storage, `SDN.Use` on the bridges |
| `Checkpoint-`, `Remove-ProxmoxContainerSnapshot` | `VM.Snapshot` |
| `Restore-ProxmoxContainerSnapshot` | `VM.Snapshot` or `VM.Snapshot.Rollback` |
| `Add-`, `Set-`, `Remove-ProxmoxContainerNetworkAdapter` | `VM.Config.Network`, and `SDN.Use` on the bridge |
| `Add-ProxmoxContainerMountPoint`, `Remove-ProxmoxContainerMountPoint` | `VM.Config.Disk`, and `Datastore.AllocateSpace` on the storage |
| `Resize-ProxmoxContainerDisk` | `VM.Config.Disk`, and `Datastore.AllocateSpace` on the storage |
| `Move-ProxmoxContainer` | `VM.Migrate` (plus `VM.Config.Disk` and `Datastore.AllocateSpace` with `-DestinationStorage`) |
| `Move-ProxmoxContainerStorage` | `VM.Config.Disk`, and `Datastore.AllocateSpace` on the destination storage |
| `Unlock-ProxmoxVM` | `VM.Config.Options`, and the `root@pam` user |
| `Unlock-ProxmoxContainer` | Not possible through the API; use `pct unlock` as root on the node |

Bind mounts and device mounts can only be created or changed by `root@pam`.
