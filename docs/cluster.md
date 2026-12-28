# Cluster: pools, high availability, replication, and SDN

These commands manage cluster-wide features of Proxmox VE: resource pools, high availability (HA), storage replication, and software-defined networking (SDN). They talk to the `/pools` and `/cluster/...` API, so they don't take `-Node`; any node of the cluster can answer. All of them accept `-Connection` (see [commands.md](commands.md)), and every command that changes something supports `-WhatIf` and `-Confirm`.

Written against the Proxmox VE 9.3 API. Resource pools need Proxmox VE 8.1 or later (the `/pools` endpoint with `poolid` as a parameter).

- [Resource pools](#resource-pools): `Get-ProxmoxPool`, `New-ProxmoxPool`, `Remove-ProxmoxPool`, `Add-ProxmoxPoolMember`, `Remove-ProxmoxPoolMember`
- [High availability](#high-availability): `Get-ProxmoxHAResource`, `Add-ProxmoxHAResource`, `Set-ProxmoxHAResource`, `Remove-ProxmoxHAResource`, `Get-ProxmoxHAStatus`
- [Storage replication](#storage-replication): `Get-ProxmoxReplicationJob`, `New-ProxmoxReplicationJob`, `Remove-ProxmoxReplicationJob`
- [SDN](#sdn): `Get-ProxmoxSdnZone`, `New-ProxmoxSdnZone`, `Remove-ProxmoxSdnZone`, `Get-ProxmoxSdnVnet`, `New-ProxmoxSdnVnet`, `Remove-ProxmoxSdnVnet`, `Submit-ProxmoxSdnChange`
- [Required privileges](#required-privileges)

---

## Resource pools

A pool groups VMs, containers, and storage so you can grant roles on all of them at once (`Grant-ProxmoxPermission -Path /pool/<name>`), for example per team or project. A guest can be in only one pool. Hyper-V has no direct equivalent; pools are closest to SCVMM host groups or clouds used for delegation.

### Get-ProxmoxPool

Lists pools with their members, sorted by name. Members are read with one extra request per pool.

| Parameter | Default | Description |
| --- | --- | --- |
| `-Name` | `*` | Pool name. Wildcards are supported. |

Output: `PSProxmox.Pool` with `Name`, `Comment`, `Members`, `VMIds` (VMs and containers), `Storages` (storage IDs, without duplicates per node), and `Connection`. Each member has `Type` (`vm`, `lxc`, or `storage`), `VMId`, `Name`, `Node`, `Storage`, and `Id`.

```powershell
Get-ProxmoxPool
(Get-ProxmoxPool -Name prod).VMIds
```

### New-ProxmoxPool

| Parameter | Default | Description |
| --- | --- | --- |
| `-Name` | *required* | Pool name: letters, digits, `-`, `_`, and `.`. |
| `-Comment` | | Description. |
| `-PassThru` | | Return the created pool. |

```powershell
New-ProxmoxPool -Name web -Comment 'Web servers' -PassThru
```

### Remove-ProxmoxPool

Deletes a pool. **Proxmox only deletes empty pools**: remove its guests and storage with `Remove-ProxmoxPoolMember` first, otherwise the command fails with a message saying so. Guests and storage aren't affected. Asks for confirmation (`ConfirmImpact` High). `-Name` is accepted from the pipeline.

```powershell
$pool = Get-ProxmoxPool -Name web
Remove-ProxmoxPoolMember -Name web -VMId $pool.VMIds -Storage $pool.Storages
Remove-ProxmoxPool -Name web -Confirm:$false
```

### Add-ProxmoxPoolMember and Remove-ProxmoxPoolMember

Add guests and storage to a pool, or remove them. Guests piped in are collected and sent in a single request at the end of the pipeline (`PUT /pools` with `vms` and `storage`; removal adds `delete=1`).

| Parameter | Default | Description |
| --- | --- | --- |
| `-Name` | *required* | Pool name. Not taken from the pipeline, because piped VMs have their own `Name`. |
| `-VMId` | | VM and container IDs. Accepted from the pipeline by property name. |
| `-Storage` | | Storage IDs, for example `local-zfs`. |
| `-AllowMove` | | `Add-` only. Move guests that are already in another pool instead of failing (`allow-move`). |
| `-PassThru` | | Return the updated pool. |

At least one `-VMId` or `-Storage` is required.

```powershell
Get-ProxmoxVM -Name web* | Add-ProxmoxPoolMember -Name web
Add-ProxmoxPoolMember -Name web -VMId 101, 102 -Storage local-zfs -AllowMove
Remove-ProxmoxPoolMember -Name web -VMId 101
```

---

## High availability

The HA manager restarts a guest on another node when its node fails, like a clustered VM role in a Hyper-V failover cluster. The guest's disks must be on shared storage, or replicated with [storage replication](#storage-replication) (accepting data loss since the last sync). HA needs a quorate cluster; Proxmox recommends at least three nodes (or two plus a QDevice).

Proxmox VE 9 replaced HA groups with HA rules (node affinity and resource affinity). These commands manage HA resources only; configure rules in the web UI under **Datacenter > HA > Affinity Rules**.

### Get-ProxmoxHAResource

| Parameter | Description |
| --- | --- |
| `-VMId` | Only this guest. Accepted from the pipeline by property name. |
| `-GuestType` | `VM` or `Container`. |

Output: `PSProxmox.HAResource` with `Sid` (for example `vm:101`), `GuestType` (`VM` or `Container`), `VMId`, `State` (`started`, `stopped`, `disabled`, or `ignored`), `MaxRestart`, `MaxRelocate`, `Failback` and `AutoRebalance` (when Proxmox returns them), `Comment`, and `Connection`. Missing `State`, `MaxRestart`, and `MaxRelocate` values are shown as Proxmox's defaults (`started`, 1, 1).

```powershell
Get-ProxmoxHAResource
Get-ProxmoxVM -Name sql* | Get-ProxmoxHAResource
```

### Add-ProxmoxHAResource

| Parameter | Default | Description |
| --- | --- | --- |
| `-VMId` | *required* | Guest to protect. Accepted from the pipeline. |
| `-GuestType` | detected | `VM` (`vm:<id>`) or `Container` (`ct:<id>`). If omitted, the bare ID is sent and Proxmox looks up the type, so piped containers work too. |
| `-State` | `Started` | `Started`, `Stopped`, `Disabled`, or `Ignored`. |
| `-MaxRestart` | Proxmox: 1 | Restart attempts on the same node after a failed start (0–10). |
| `-MaxRelocate` | Proxmox: 1 | Attempts to move the guest to another node (0–10). |
| `-Failback` | Proxmox: `$true` | Move back to the preferred node from node affinity rules when it returns. |
| `-Comment` | | Description. |
| `-PassThru` | | Return the created resource. |

```powershell
Add-ProxmoxHAResource -VMId 101 -MaxRestart 2 -PassThru
Get-ProxmoxContainer -Name dns* | Add-ProxmoxHAResource
```

### Set-ProxmoxHAResource

Changes only the settings you pass: `-State`, `-MaxRestart`, `-MaxRelocate`, `-Failback`, and `-Comment` (an empty string clears it). Identify the resource with `-Sid` or `-VMId`; both are accepted from the pipeline, and `-Sid` wins when both are present.

To shut down an HA-managed guest, set `-State Stopped`. Stopping it directly makes HA start it again.

```powershell
Set-ProxmoxHAResource -VMId 101 -State Stopped
Get-ProxmoxHAResource | Set-ProxmoxHAResource -MaxRelocate 2 -PassThru
```

### Remove-ProxmoxHAResource

Stops HA from managing the guest; the guest keeps running. Proxmox also removes it from HA rules that reference it. Takes `-Sid` or `-VMId` from the pipeline. `ConfirmImpact` Medium.

```powershell
Remove-ProxmoxHAResource -VMId 101 -Confirm:$false
```

### Get-ProxmoxHAStatus

Returns the live state of the HA stack from `/cluster/ha/status/current`. `-Type` filters to `Quorum`, `Master`, `LRM`, and/or `Service`.

Output: `PSProxmox.HAStatus` with `Type`, `Id`, `Node`, `Status` (Proxmox's status text), `State`, `Sid` and `VMId` (services), `RequestedState`, `CrmState`, `Quorate` (quorum entry), `MaxRestart`, `MaxRelocate`, `Timestamp`, and `Connection`.

```powershell
Get-ProxmoxHAStatus
Get-ProxmoxHAStatus -Type Service | Where-Object State -NE started
```

---

## Storage replication

Replication copies a guest's disks to another node on a schedule using ZFS snapshots, similar to Hyper-V Replica between hosts. **All of the guest's disks must be on ZFS storage that exists on both nodes.** Jobs are cluster-wide; Proxmox runs each one on the node the guest is on and follows the guest after migration.

### Get-ProxmoxReplicationJob

| Parameter | Description |
| --- | --- |
| `-VMId` | Only jobs for this guest. Accepted from the pipeline by property name. |
| `-Id` | Only this job, for example `101-0`. |
| `-IncludeStatus` | Also read sync status from `/nodes/<node>/replication` on every online node (one extra request per node). |

Output: `PSProxmox.ReplicationJob` with `Id`, `VMId`, `JobNumber`, `SourceNode`, `TargetNode`, `Schedule` (default `*/15`), `RateLimitMbps`, `Enabled` (Proxmox's `disable` flag inverted), `Comment`, `RemovalPending`, and `Connection`. With `-IncludeStatus`, `LastSync`, `LastTry`, `NextSync`, `Duration`, `FailCount`, and `Error` are filled in; otherwise they're empty.

```powershell
Get-ProxmoxReplicationJob
Get-ProxmoxReplicationJob -IncludeStatus | Where-Object FailCount -GT 0
```

### New-ProxmoxReplicationJob

The job ID is `<VMId>-<n>`, using the first free number for that guest.

| Parameter | Default | Description |
| --- | --- | --- |
| `-VMId` | *required* | Guest to replicate. Accepted from the pipeline. |
| `-TargetNode` | *required* | Node to replicate to. Not the guest's own node. |
| `-Schedule` | `*/15` | Proxmox calendar event, for example `*/5`, `hourly`, or `'mon..fri 22:00'`. |
| `-RateLimitMbps` | unlimited | Bandwidth limit in megabytes per second. |
| `-Comment` | | Description. |
| `-Disabled` | | Create the job disabled. |
| `-PassThru` | | Return the created job. |

```powershell
New-ProxmoxReplicationJob -VMId 101 -TargetNode pve02 -PassThru
Get-ProxmoxVM -Name sql* | New-ProxmoxReplicationJob -TargetNode pve03 -Schedule '*/5' -RateLimitMbps 50
```

### Remove-ProxmoxReplicationJob

Marks a job for removal. Proxmox then deletes the replicated volumes on the target and the replication snapshots on the source in the background. `-Id` is accepted from the pipeline. `ConfirmImpact` Medium.

| Parameter | Description |
| --- | --- |
| `-Id` | Job ID, for example `101-0`. |
| `-Force` | Remove the job configuration immediately without cleanup (`force=1`), for when the target node is gone. It does **not** skip confirmation. |
| `-KeepVolumes` | Keep the replicated data on the target (`keep=1`). |

```powershell
Get-ProxmoxReplicationJob -VMId 101 | Remove-ProxmoxReplicationJob -KeepVolumes -Confirm:$false
```

---

## SDN

Software-defined networking defines virtual networks once for the whole cluster. A **zone** says how traffic is carried between nodes; a **VNet** is a network inside a zone. Once applied, each VNet appears on every node of its zone as a Linux bridge with the VNet's name, and guests connect to it like any other bridge, for example `Add-ProxmoxVMNetworkAdapter -Bridge vlan20`. Think of a VNet as a Hyper-V virtual switch (or a VLAN on one) that exists on every host.

**Changes are pending until applied.** `New-` and `Remove-` commands only edit the SDN configuration. Nothing changes on the nodes until you run `Submit-ProxmoxSdnChange` (the **Apply** button in the web UI), which reloads networking on every node. Use `-Pending` on the `Get-` commands to see what is waiting.

```powershell
New-ProxmoxSdnZone -Name lab -Type Vlan -Bridge vmbr0
New-ProxmoxSdnVnet -Name vlan20 -Zone lab -Tag 20 -Alias Servers
Get-ProxmoxSdnVnet -Pending          # PendingState: new
Submit-ProxmoxSdnChange -Wait
Add-ProxmoxVMNetworkAdapter -VMId 101 -Bridge vlan20
```

### Get-ProxmoxSdnZone

| Parameter | Description |
| --- | --- |
| `-Name` | Zone name. Wildcards are supported. |
| `-Type` | `Simple`, `Vlan`, `Qinq`, `Vxlan`, or `Evpn`. |
| `-Pending` | Include unapplied changes (`pending=1`) and fill in `PendingState`. |

Output: `PSProxmox.SdnZone` with `Name`, `Type`, `Bridge`, `Tag`, `Mtu`, `Nodes`, `Peers`, `Controller`, `Ipam`, `PendingState` (`new`, `changed`, `deleted`, or empty), `Pending` (Proxmox's raw pending values), and `Connection`. With `-Pending`, pending values are shown in place of the running ones.

### New-ProxmoxSdnZone

| Parameter | Description |
| --- | --- |
| `-Name` | *Required.* 2–8 lowercase letters and digits, starting with a letter. |
| `-Type` | *Required.* `Simple` (isolated per node, optionally routed/NATed), `Vlan`, `Qinq`, `Vxlan`, or `Evpn`. |
| `-Bridge` | Bridge that carries the VLANs. Required for `Vlan` and `Qinq`. |
| `-Tag` | Service (outer) VLAN tag. Required for `Qinq`. |
| `-Peers` | Node IP addresses. Required for `Vxlan`. |
| `-Controller` | EVPN controller. Required for `Evpn`, which also needs `-Options @{ 'vrf-vxlan' = <VNI> }`. |
| `-Mtu` | MTU of the VNet bridges. VXLAN needs 50 bytes less than the underlay, for example 1450. |
| `-Nodes` | Nodes to deploy the zone on. Default: all. |
| `-Ipam` | IPAM for subnets, for example `pve`. |
| `-Options` | Hashtable of any other Proxmox zone setting, sent as is, for example `@{ dhcp = 'dnsmasq' }`. Can't contain `zone` or `type`. |
| `-PassThru` | Return the zone (read with `-Pending`). |

Missing required settings for the chosen type are reported before anything is sent. Evpn, Qinq, and Faucet details beyond these are passed through `-Options` and validated by Proxmox.

```powershell
New-ProxmoxSdnZone -Name isolated -Type Simple -Ipam pve -Options @{ dhcp = 'dnsmasq' }
New-ProxmoxSdnZone -Name overlay -Type Vxlan -Peers 10.0.0.11, 10.0.0.12, 10.0.0.13 -Mtu 1450
```

### Remove-ProxmoxSdnZone

Deletes a zone (pending until applied). Delete its VNets first. `-Name` is accepted from the pipeline. `ConfirmImpact` High.

```powershell
Remove-ProxmoxSdnZone -Name lab
Submit-ProxmoxSdnChange
```

### Get-ProxmoxSdnVnet

| Parameter | Description |
| --- | --- |
| `-Name` | VNet name. Wildcards are supported. |
| `-Zone` | Only VNets in this zone. Wildcards are supported. |
| `-Pending` | Include unapplied changes and fill in `PendingState`. |

Output: `PSProxmox.SdnVnet` with `Name`, `Zone`, `Tag`, `Alias`, `VlanAware`, `IsolatePorts`, `PendingState`, `Pending`, and `Connection`.

```powershell
Get-ProxmoxSdnVnet -Zone lab
```

### New-ProxmoxSdnVnet

| Parameter | Description |
| --- | --- |
| `-Name` | *Required.* Becomes the bridge name: 2–8 lowercase letters and digits, starting with a letter. |
| `-Zone` | *Required.* Zone of the VNet. |
| `-Tag` | VLAN tag (`Vlan`/`Qinq` zones) or VXLAN VNI (`Vxlan`/`Evpn` zones). Not used in `Simple` zones. |
| `-Alias` | Friendly description. |
| `-VlanAware` | Let guests send their own VLAN-tagged traffic. |
| `-IsolatePorts` | Guests on the VNet can only reach the uplink, not each other. |
| `-PassThru` | Return the VNet (read with `-Pending`). |

### Remove-ProxmoxSdnVnet

Deletes a VNet (pending until applied). Disconnect guests from it first. `-Name` is accepted from the pipeline. `ConfirmImpact` High.

```powershell
Get-ProxmoxSdnVnet -Zone lab | Remove-ProxmoxSdnVnet -Confirm:$false
Submit-ProxmoxSdnChange -Wait
```

### Submit-ProxmoxSdnChange

Applies all pending zone, VNet, and subnet changes to every node (`PUT /cluster/sdn`). Returns the task UPID, or with `-Wait` (and `-TimeoutSeconds`, default 600) waits for the task and returns its final status. Supports `-WhatIf`.

```powershell
Submit-ProxmoxSdnChange -Wait
```

---

## Required privileges

Taken from the permission checks in the Proxmox VE 9.3 API schema. Check role contents with `Get-ProxmoxRole`.

| Commands | Privileges | Built-in roles |
| --- | --- | --- |
| `Get-ProxmoxPool` | `Pool.Audit` on `/pool/<name>` (pools you can't audit are hidden) | `PVEPoolUser`, `PVEAuditor` |
| `New-`, `Remove-ProxmoxPool` | `Pool.Allocate` on `/pool/<name>` | `PVEPoolAdmin` |
| `Add-`, `Remove-ProxmoxPoolMember` | `Pool.Allocate` on the pool, plus the right to modify permissions on each guest and storage you add or remove | `PVEPoolAdmin` plus access to the guests/storage |
| `Get-ProxmoxHAResource`, `Get-ProxmoxHAStatus` | `Sys.Audit` on `/` | `PVEAuditor` |
| `Add-`, `Set-`, `Remove-ProxmoxHAResource` | `Sys.Console` on `/` | `PVESysAdmin`, `Administrator` |
| `Get-ProxmoxReplicationJob` | `VM.Audit` on `/vms/<id>` (other jobs are hidden) | `PVEAuditor` |
| `New-`, `Remove-ProxmoxReplicationJob` | `VM.Replicate` on `/vms/<id>` | `PVEVMAdmin`, `Administrator` |
| `Get-ProxmoxSdnZone`, `Get-ProxmoxSdnVnet` | `SDN.Audit` or `SDN.Allocate` on `/sdn/zones/<zone>` | `PVEAuditor`, `PVESDNAdmin` |
| `New-`, `Remove-ProxmoxSdnZone` | `SDN.Allocate` on `/sdn/zones` (new) or `/sdn/zones/<zone>`; static routes in simple zones also need `Sys.Modify` on the zone's nodes | `PVESDNAdmin` |
| `New-`, `Remove-ProxmoxSdnVnet` | `SDN.Allocate` on `/sdn/zones/<zone>` | `PVESDNAdmin` |
| `Submit-ProxmoxSdnChange` | `SDN.Allocate` on `/sdn` | `PVESDNAdmin` |

Guests connecting to a VNet also need `SDN.Use` on `/sdn/zones/<zone>/<vnet>` (`PVESDNUser`).

## Caveats

- **Pools**: the exact privilege Proxmox checks on added guests and storage ("the right to modify permissions on any object you add/delete") isn't spelled out in the API schema; `Administrator` or `Permissions.Modify` always works.
- **HA**: an HA-managed guest that you stop with `Stop-ProxmoxVM` is started again by HA. Use `Set-ProxmoxHAResource -State Stopped` instead.
- **HA groups** are not supported; they were replaced by HA rules in Proxmox VE 9.
- **Replication** works only with ZFS (`zfspool`) storage, needs the same storage ID on both nodes, and can't target the guest's own node.
- **Replication privileges**: the API checks `VM.Replicate` only; storage space on the target is allocated by Proxmox itself, so `Datastore.AllocateSpace` isn't checked by these calls. Whether `VM.Replicate` is in `PVEVMAdmin` on your version can be confirmed with `Get-ProxmoxRole PVEVMAdmin`.
- **SDN**: until `Submit-ProxmoxSdnChange` runs, new VNets don't exist on the nodes and can't be used by guests. Applying reloads networking on all nodes; existing guest connections normally survive, but schedule it carefully on production clusters. The `ifupdown2` package is required on every node (it is installed by default since Proxmox VE 7).
