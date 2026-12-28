# Host management: storage, networking, nodes, and the cluster

These commands manage the Proxmox hosts themselves rather than the guests on them: the cluster-wide storage configuration, the network configuration of each node, node power, the cluster status, versions, and available package updates. They work against a connection created by `Connect-ProxmoxServer`, and the common parameters `-Connection`, `-Node`, `-Wait`, and `-TimeoutSeconds` behave as described in [commands.md](commands.md).

Several of these commands can take a node or the whole cluster out of service. They ask for confirmation by default (`ConfirmImpact` High) and support `-WhatIf`.

- [Storage configuration](#storage-configuration): `New-ProxmoxStorage`, `Set-ProxmoxStorage`, `Remove-ProxmoxStorage`
- [Host networking](#host-networking): `Get-ProxmoxNetworkInterface`, `New-ProxmoxNetworkBridge`, `New-ProxmoxNetworkVlan`, `Remove-ProxmoxNetworkInterface`, `Submit-ProxmoxNetworkChange`, `Undo-ProxmoxNetworkChange`
- [Nodes and cluster](#nodes-and-cluster): `Restart-ProxmoxNode`, `Stop-ProxmoxNode`, `Get-ProxmoxClusterStatus`, `Get-ProxmoxVersion`, `Get-ProxmoxNodeUpdate`
- [Required privileges](#required-privileges)

---

## Storage configuration

Proxmox keeps one storage configuration for the whole cluster (Datacenter > Storage in the web UI, `/etc/pve/storage.cfg`). These commands change that configuration. To list storage, use `Get-ProxmoxStorage` (see [commands.md](commands.md#get-proxmoxstorage)).

`New-ProxmoxStorage -PassThru` and `Set-ProxmoxStorage -PassThru` return a `PSProxmox.StorageConfig` object with `Name`, `Type`, `Content`, `Nodes` (empty means all nodes), `Shared`, `Enabled`, `Path`, `Server`, `Export`, `Share`, `VolumeGroup`, `ThinPool`, `Pool`, `Datastore`, `Namespace`, `Monitors`, `Portal`, `Target`, `Config` (the raw Proxmox configuration), and `Connection`. Passwords are never returned.

### New-ProxmoxStorage

Adds a storage definition. The volume group, pool, share, or datastore must already exist; this command only tells Proxmox to use it. Network storage (NFS, CIFS, CephFS) is mounted under `/mnt/pve/<name>` unless you give `-Path`.

| Parameter | Default | Description |
| --- | --- | --- |
| `-Name` | *required* | Storage ID, for example `nas-backup`. Must start with a letter. |
| `-Type` | *required* | `Dir`, `Nfs`, `Cifs`, `Lvm`, `LvmThin`, `ZfsPool`, `Pbs`, `Rbd`, `CephFs`, or `Iscsi`. |
| `-Content` | type default | One or more of `images` (VM disks), `rootdir` (container volumes), `iso`, `vztmpl` (container templates), `backup`, `snippets`, `import`. |
| `-Nodes` | all nodes | Nodes the storage is available on. |
| `-Shared` | | Mark the storage as shared (all nodes see the same data), for example a directory on a cluster file system. |
| `-Disabled` | | Add the storage disabled. |
| `-Options` | | Hashtable of extra Proxmox storage settings passed through as they are, for example `@{ 'prune-backups' = 'keep-last=7' }`. Keys already set by another parameter are rejected. |
| `-PassThru` | | Return the new storage definition. |

Type-specific parameters. Parameters that don't apply to the chosen type are rejected.

| Type | Required | Optional |
| --- | --- | --- |
| `Dir` | `-Path` (local directory) | |
| `Nfs` | `-Server`, `-Export` | `-Path` (mount point) |
| `Cifs` | `-Server`, `-Share` | `-Credential` (user name and password), `-Domain`, `-Path` |
| `Lvm` | `-VolumeGroup` | |
| `LvmThin` | `-VolumeGroup`, `-ThinPool` | |
| `ZfsPool` | `-Pool` (pool or dataset, for example `tank/vm`) | |
| `Pbs` | `-Server`, `-Datastore`, `-Credential` (user such as `backup@pbs`, or token ID such as `backup@pbs!pve` with the secret as password) | `-Fingerprint` (needed unless the certificate is trusted), `-Namespace` |
| `Rbd` | | `-Pool` (Proxmox defaults to `rbd`), `-Monitors` (only for external Ceph), `-Namespace` |
| `CephFs` | | `-Monitors` (only for external Ceph), `-Path` |
| `Iscsi` | `-Portal`, `-Target` (IQN) | |

The password in `-Credential` is sent to Proxmox, which stores it in `/etc/pve/priv/storage/`; it is not kept by PSProxmox.

```powershell
New-ProxmoxStorage -Name nas -Type Nfs -Server 10.0.0.5 -Export /srv/pve -Content iso, backup
New-ProxmoxStorage -Name smb -Type Cifs -Server fs01 -Share pve -Credential (Get-Credential) -Domain LAB -Content backup
New-ProxmoxStorage -Name pbs -Type Pbs -Server pbs01 -Datastore main -Credential (Get-Credential 'backup@pbs') -Fingerprint 'AB:CD:...'
New-ProxmoxStorage -Name fast -Type LvmThin -VolumeGroup nvme -ThinPool data -Content images, rootdir -Nodes pve01 -PassThru
```

### Set-ProxmoxStorage

Changes a storage definition. Only the settings you pass change. Connection settings such as the server or path of most types can't be changed by Proxmox; remove and add the storage instead.

| Parameter | Description |
| --- | --- |
| `-Name` (alias `-Storage`) | Storage ID. Accepted from the pipeline, so `Get-ProxmoxStorage` output can be piped in. |
| `-Content` | Content types, replacing the current list. |
| `-Nodes` | Nodes, replacing the current list. `@()` makes the storage available on all nodes. |
| `-Disabled` | `$true` disables, `$false` enables the storage. |
| `-Enabled` | `$true` enables, `$false` disables the storage. Can't be combined with `-Disabled`. |
| `-Options` | Other settings passed through as they are. A key with a `$null` value removes that setting. |
| `-PassThru` | Return the updated storage definition. |

```powershell
Set-ProxmoxStorage -Name nas -Content iso, vztmpl, backup
Set-ProxmoxStorage -Name nas -Enabled $false
Set-ProxmoxStorage -Name pbs -Options @{ 'prune-backups' = 'keep-daily=7,keep-weekly=4' }
```

### Remove-ProxmoxStorage

Removes a storage definition. **This only removes the definition, not the data**: disk images, backups, and ISO images stay on the storage, and the share, volume group, or pool is left as it is. Guests that still reference volumes on the storage won't start until it is added again. Prompts for confirmation unless you pass `-Confirm:$false`. `-Name` (alias `-Storage`) is accepted from the pipeline.

```powershell
Remove-ProxmoxStorage -Name old-nas
```

---

## Host networking

Network changes on a Proxmox node are staged: creating or removing an interface writes `/etc/network/interfaces.new` and nothing changes on the running host until you apply it with `Submit-ProxmoxNetworkChange`, or discard it with `Undo-ProxmoxNetworkChange`. This is the same as the **Apply Configuration** and **Revert** buttons on a node's Network page.

> **Caution:** Applying a wrong change, for example to the bridge, address, or gateway you use to reach the node, can cut off access to it. Keep console or out-of-band access (IPMI, iDRAC, iLO) at hand when changing the management network.

### Get-ProxmoxNetworkInterface

Lists the network configuration of a node, similar to `Get-NetAdapter` and `Get-VMSwitch` on a Hyper-V host: physical network cards (`eth`), bonds, Linux bridges, VLANs, and Open vSwitch interfaces. The list already includes pending (not yet applied) changes.

| Parameter | Description |
| --- | --- |
| `-Node` | Node to list. Defaults to the connection's default node. Accepted from the pipeline, so `Get-ProxmoxNode` output can be piped in. |
| `-Name` | Only interfaces with this name. Supports wildcards, for example `vmbr*`. |
| `-Type` | Only this type: `eth`, `bond`, `bridge`, `vlan`, `alias`, `OVSBridge`, `OVSBond`, `OVSPort`, `OVSIntPort`, `fabric`, `vnet`, `any_bridge` (Linux and OVS bridges, including SDN VNets), or `any_local_bridge`. Filtered by Proxmox. |

Output: `PSProxmox.NetworkInterface` with `Name`, `Type`, `Active` (running on the host now), `Autostart`, `Method` (`static`, `manual`, `dhcp`), `CIDR`, `Address`, `Gateway`, `Method6`, `CIDR6`, `Gateway6`, `BridgePorts`, `VlanAware`, `VlanId`, `VlanRawDevice`, `BondSlaves`, `BondMode`, `Mtu`, `Comment`, `PendingChanges`, `Node`, and `Connection`. For OVS interfaces, `BridgePorts`, `BondSlaves`, and `VlanId` come from `ovs_ports`, `ovs_bonds`, and `ovs_tag`.

**Limitation:** Proxmox reports pending changes only as one text diff for the whole node, returned next to the interface list rather than in it. The module's API helper returns only the list, so `PendingChanges` is currently always empty and no per-interface pending flag is available. Check the node's Network page in the web UI to see the diff before running `Submit-ProxmoxNetworkChange`. A newly created interface typically shows `Active` as `False` until the changes are applied.

```powershell
Get-ProxmoxNetworkInterface
Get-ProxmoxNetworkInterface -Node pve02 -Type bridge
Get-ProxmoxNode | Get-ProxmoxNetworkInterface -Name vmbr0
```

### New-ProxmoxNetworkBridge

Creates a Linux bridge, the Proxmox equivalent of a Hyper-V virtual switch. With `-Ports` it's connected to physical network cards or bonds (like an external switch); without ports it's internal to the node. The change is pending until applied.

| Parameter | Default | Description |
| --- | --- | --- |
| `-Name` | *required* | Bridge name, usually `vmbr` and a number, for example `vmbr1`. |
| `-Ports` | | Network cards or bonds to add, for example `eno2`. Sent space-separated as Proxmox expects. Each port can belong to only one bridge. |
| `-CIDR` | | IPv4 address of the host on the bridge, for example `10.0.0.10/24`. |
| `-Gateway` | | IPv4 default gateway. Requires `-CIDR`. Only one interface per node can have a default gateway. |
| `-CIDR6` | | IPv6 address in CIDR form. |
| `-Gateway6` | | IPv6 default gateway. Requires `-CIDR6`. |
| `-VlanAware` | | Make the bridge VLAN aware, so guest network cards can use VLAN tags. |
| `-Autostart` | `$true` | Start the bridge at boot. |
| `-Comment` | | Comment. |
| `-Mtu` | | MTU, 1280 to 65520, for example `9000`. |
| `-PassThru` | | Return the new bridge as a `PSProxmox.NetworkInterface`. |

```powershell
New-ProxmoxNetworkBridge -Name vmbr1 -Ports eno2 -VlanAware -Comment 'VM traffic'
Submit-ProxmoxNetworkChange
```

### New-ProxmoxNetworkVlan

Creates a host VLAN interface, for example to give the node an address in a storage or management VLAN. Guest network cards don't need this; set their VLAN with `Set-ProxmoxVMNetworkAdapter -VlanId` on a VLAN-aware bridge. The change is pending until applied.

Three naming styles are supported:

- `<device>.<tag>`, for example `vmbr0.20`: the device and tag come from the name. `-VlanId` and `-RawDevice` are optional and must match.
- `vlan<tag>`, for example `vlan20`: `-RawDevice` is required.
- Any other name, for example `mgmt`: both `-VlanId` and `-RawDevice` are required.

| Parameter | Default | Description |
| --- | --- | --- |
| `-Name` | *required* | Interface name, see above. |
| `-VlanId` | | VLAN tag, 1 to 4094. |
| `-RawDevice` | | Interface the VLAN runs on, for example `vmbr0` or `bond0`. |
| `-CIDR` | | IPv4 address in CIDR form. |
| `-Gateway` | | IPv4 default gateway. Requires `-CIDR`. |
| `-Comment` | | Comment. |
| `-Autostart` | `$true` | Start the interface at boot. |
| `-PassThru` | | Return the new interface. |

```powershell
New-ProxmoxNetworkVlan -Name vmbr0.20 -CIDR 10.0.20.5/24 -Comment Storage
New-ProxmoxNetworkVlan -Name vlan30 -RawDevice bond0
New-ProxmoxNetworkVlan -Name mgmt -VlanId 40 -RawDevice vmbr0 -CIDR 10.0.40.5/24
```

### Remove-ProxmoxNetworkInterface

Removes an interface from the node's network configuration. The change is pending until applied. Prompts for confirmation unless you pass `-Confirm:$false`. `-Name` (alias `-Iface`) and `-Node` are accepted from the pipeline.

```powershell
Get-ProxmoxNetworkInterface -Name vmbr9 | Remove-ProxmoxNetworkInterface
```

### Submit-ProxmoxNetworkChange

Applies the pending network changes of a node and reloads its networking (`ifreload -a`). Prompts for confirmation with a warning that a wrong change can cut off access to the node, unless you pass `-Confirm:$false`. Returns the UPID of the reload task, or with `-Wait` its final status. `-Node` is accepted from the pipeline.

```powershell
Submit-ProxmoxNetworkChange -Node pve01 -Wait
```

### Undo-ProxmoxNetworkChange

Discards all pending network changes on a node. The running configuration isn't touched.

```powershell
Undo-ProxmoxNetworkChange -Node pve01
```

---

## Nodes and cluster

### Restart-ProxmoxNode and Stop-ProxmoxNode

Reboot or shut down a Proxmox host, like `Restart-Computer` and `Stop-Computer` on a Hyper-V host. While the node goes down, Proxmox shuts down or stops its running guests; guests set to start at boot start again when the node comes back. In a cluster, migrate guests away first if they must keep running, and make sure the remaining nodes keep quorum.

`-Node` is mandatory: there is deliberately no fallback to the connection's default node. It's accepted from the pipeline, so `Get-ProxmoxNode` output can be piped in. Both commands prompt for confirmation unless you pass `-Confirm:$false`, and return nothing; the node goes down a few seconds after the request.

A node that was shut down can't be powered on through the Proxmox API. Use its power button, IPMI/iDRAC/iLO, or Wake-on-LAN.

```powershell
Restart-ProxmoxNode -Node pve02
Stop-ProxmoxNode -Node pve03
```

### Get-ProxmoxClusterStatus

Returns one `PSProxmox.ClusterStatus` object with `Name`, `Quorate`, `NodeCount` (including offline nodes), `OnlineNodeCount`, `Version` (corosync configuration version), `IsCluster`, `Nodes`, and `Connection`. `Nodes` holds `PSProxmox.ClusterNodeStatus` objects with `Name`, `NodeId`, `Online`, `Local` (the node you're connected to), `IP`, `Level` (subscription level, empty without a subscription), and `Connection`.

For a standalone host that isn't part of a cluster, `Name` and `Version` are empty, `IsCluster` is `$false`, `Quorate` is `$true`, and `Nodes` holds just that host.

```powershell
Get-ProxmoxClusterStatus
(Get-ProxmoxClusterStatus).Nodes | Where-Object { -not $_.Online }
```

### Get-ProxmoxVersion

Returns the Proxmox VE version of the connected server, or with `-Node` of each listed node. `-Node` takes several names and is accepted from the pipeline.

Output: `PSProxmox.Version` with `Node` (empty without `-Node`), `Version` (the full pve-manager package version, for example `9.3.1`), `Release` (for example `9.3`), `RepositoryId` (git revision), and `Connection`.

```powershell
Get-ProxmoxVersion
Get-ProxmoxNode | Get-ProxmoxVersion
```

### Get-ProxmoxNodeUpdate

Lists the package updates available on a node, from the package lists Proxmox last downloaded (it refreshes them daily). `-Refresh` downloads them again first (`apt-get update`) and waits up to `-TimeoutSeconds` (default `600`) for that. The command doesn't install updates.

Output: `PSProxmox.NodeUpdate` with `Package`, `CurrentVersion`, `NewVersion`, `Priority`, `Section`, `Origin` (for example `Proxmox` or `Debian`), `Title`, `Description`, `Node`, and `Connection`.

```powershell
Get-ProxmoxNodeUpdate -Refresh
Get-ProxmoxNode | Get-ProxmoxNodeUpdate | Group-Object Node
```

---

## Required privileges

Checked against the Proxmox VE 9 API source (`pve-manager` and `pve-storage`). Paths are ACL paths for `Grant-ProxmoxPermission`.

| Command | Privilege | Path |
| --- | --- | --- |
| `New-ProxmoxStorage`, `Set-ProxmoxStorage`, `Remove-ProxmoxStorage` | `Datastore.Allocate` | `/storage` |
| `-PassThru` of `New-`/`Set-ProxmoxStorage` (reads the definition) | `Datastore.Allocate` | `/storage/<name>` |
| `Get-ProxmoxNetworkInterface` | any authenticated user; bridges are only listed with `SDN.Audit` or `SDN.Use` on `/sdn/zones/localnetwork/<bridge>` (or as `root@pam`) | `/nodes/<node>` |
| `New-ProxmoxNetworkBridge -PassThru`, `New-ProxmoxNetworkVlan -PassThru` (read one interface) | `Sys.Audit` | `/nodes/<node>` |
| `New-ProxmoxNetworkBridge`, `New-ProxmoxNetworkVlan`, `Remove-ProxmoxNetworkInterface`, `Submit-ProxmoxNetworkChange`, `Undo-ProxmoxNetworkChange` | `Sys.Modify` | `/nodes/<node>` |
| `Restart-ProxmoxNode`, `Stop-ProxmoxNode` | `Sys.PowerMgmt` | `/nodes/<node>` |
| `Get-ProxmoxClusterStatus` | `Sys.Audit` | `/` |
| `Get-ProxmoxVersion` | any authenticated user | |
| `Get-ProxmoxNodeUpdate` | `Sys.Audit` or `Sys.Modify` | `/nodes/<node>` |
| `Get-ProxmoxNodeUpdate -Refresh` | `Sys.Modify` (in addition) | `/nodes/<node>` |

The built-in `PVEAdmin` role doesn't include `Sys.PowerMgmt` or `Sys.Modify`; use `Administrator`, or a custom role, for node power and network changes.
