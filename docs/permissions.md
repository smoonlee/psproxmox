# Permissions

Proxmox checks every API call against the privileges of the user or API token making it. This page lists what each area of PSProxmox needs, and which built-in roles provide it. Role contents below are from Proxmox VE 9; check yours with `Get-ProxmoxRole`.

An API token with **Privilege Separation** has only the roles granted to the token itself. Proxmox hides objects that a token can't audit rather than returning errors, so missing read permissions show up as empty lists.

## By area

| Area | Commands | Privileges | Built-in roles |
| --- | --- | --- | --- |
| Discovery | `Get-ProxmoxNode`, `Get-ProxmoxStorage`, `Get-ProxmoxISO`, `Get-ProxmoxNetworkBridge`, `Get-ProxmoxTask` | `Sys.Audit`, `Datastore.Audit`, `VM.Audit` | `PVEAuditor` |
| Reading VMs and containers | `Get-ProxmoxVM`, `Get-ProxmoxContainer`, drive, snapshot, and backup listings | `VM.Audit` | `PVEAuditor` |
| VM IP addresses | `Get-ProxmoxVM` (`IPAddresses`) | `VM.GuestAgent.Audit` (VE 9) or `VM.Monitor` (VE 8) | `PVEAuditor`, `PVEVMAdmin` |
| Power | `Start-`, `Stop-`, `Restart-`, `Suspend-`, `Resume-`, `Save-ProxmoxVM`, container power commands | `VM.PowerMgmt` | `PVEVMAdmin`, `PVEVMUser` |
| Creating and changing VMs and containers | `New-`, `Set-`, `Remove-ProxmoxVM`, `ConvertTo-ProxmoxVMTemplate`, container equivalents, drive and network adapter commands | `VM.Allocate`, `VM.Config.*`, `VM.Clone` | `PVEVMAdmin` |
| Disks | `New-ProxmoxVM -DiskSizeBytes`, `Add-ProxmoxVMHardDiskDrive`, `Move-ProxmoxVMStorage`, `New-ProxmoxContainer` | `Datastore.AllocateSpace` on the storage | `PVEDatastoreUser` |
| Network cards on a bridge | `New-ProxmoxVM`, `Add-`/`Set-ProxmoxVMNetworkAdapter`, `New-ProxmoxContainer` | `SDN.Use` on the bridge (VE 8+) | `PVESDNUser` |
| Snapshots | `Checkpoint-`, `Restore-`, `Remove-ProxmoxVMSnapshot` | `VM.Snapshot`, `VM.Snapshot.Rollback` | `PVEVMAdmin` |
| Migration | `Move-ProxmoxVM` | `VM.Migrate` | `PVEVMAdmin` |
| Backups | `Backup-ProxmoxVM`, `Restore-ProxmoxBackup`, `Remove-ProxmoxBackup` | `VM.Backup`, plus `Datastore.AllocateSpace` on the backup storage | `PVEVMAdmin` + `PVEDatastoreUser` |
| Pruning backups | `Invoke-ProxmoxBackupPrune` (including `-WhatIf`) | `Datastore.Allocate` on the storage | `PVEDatastoreAdmin` |
| Scheduled backup jobs | `Get-ProxmoxBackupJob`; `New-`, `Set-`, `Remove-ProxmoxBackupJob` | `Sys.Audit` to list; `Sys.Modify` to change | `PVEAuditor`; `Administrator` only |
| Guest agent commands | `Invoke-ProxmoxVMGuestCommand`; `Get-ProxmoxVMGuestInfo` | `VM.GuestAgent.Unrestricted`; `VM.GuestAgent.Audit` (VE 9) | `PVEVMAdmin`; `PVEAuditor` |
| Usage history | `Measure-ProxmoxVM`, `Measure-ProxmoxContainer` | `VM.Audit` | `PVEAuditor` |
| ISO upload | `Send-ProxmoxISO` | `Datastore.AllocateTemplate` on the storage | `PVEDatastoreAdmin` |
| ISO and container template downloads | `Save-ProxmoxISO`, `Save-ProxmoxContainerTemplate`, `Remove-ProxmoxISO` | `Datastore.AllocateTemplate` on the storage; `Save-ProxmoxISO` also needs `Sys.Audit` and `Sys.Modify` on the node | `PVEDatastoreAdmin`; `Sys.Modify` is only in `Administrator` |
| Listing users, tokens, roles, and permissions | `Get-ProxmoxUser`, `Get-ProxmoxApiToken`, `Get-ProxmoxRole`, `Get-ProxmoxPermission` | `Sys.Audit` | `PVEAuditor` |
| Managing users, groups, and tokens | `New-`/`Set-`/`Remove-ProxmoxUser`, group commands, `New-`/`Remove-ProxmoxApiToken` | `User.Modify` (groups also `Group.Allocate`) | `PVEUserAdmin` |
| Managing permissions | `Grant-`/`Revoke-ProxmoxPermission` | `Permissions.Modify` | `Administrator` only |
| Removing locks | `Unlock-ProxmoxVM` | The `root@pam` user signed in with a password; API tokens are refused | — |
| Container snapshots, network adapters, mount points, moves, and clones | See [containers.md](containers.md#privileges) | Same as the VM equivalents | `PVEVMAdmin` + `PVEDatastoreUser` + `PVESDNUser` |
| Firewall | See [firewall.md](firewall.md) | `VM.Config.Network` for guests; `Sys.Modify` for nodes, the cluster, and security groups | `PVEVMAdmin` for guests; `Administrator` only otherwise |
| Storage configuration, node networking, node power, updates | See [host.md](host.md#required-privileges) | `Datastore.Allocate`; `Sys.Modify`; `Sys.PowerMgmt` | `PVEDatastoreAdmin`; `Administrator` only |
| Pools, HA, replication, SDN | See [cluster.md](cluster.md#required-privileges) | `Pool.Allocate`; `Sys.Console`; `VM.Replicate`; `SDN.Allocate` | `PVEPoolAdmin`; `PVESysAdmin`; `PVEVMAdmin`; `PVESDNAdmin` |

## Suggested token setups

**Read-only monitoring:**

```powershell
Grant-ProxmoxPermission -Principal 'automation@pve!monitor' -Role PVEAuditor -Path /
```

**VM and container automation**, covering everything except downloads and access management:

```powershell
Grant-ProxmoxPermission -Principal 'automation@pve!deploy' -Role PVEAuditor, PVEVMAdmin, PVEDatastoreUser, PVESDNUser -Path /
```

**Everything**, for a lab: `Administrator` on `/`, or a token without privilege separation for `root@pam`.

A token can never do more than its user, so grant the user the same roles, or use `root@pam`.

## Creating a token with PSProxmox

With a connection that can manage users and permissions:

```powershell
New-ProxmoxUser automation@pve -Comment 'Automation'
Grant-ProxmoxPermission -Principal automation@pve -Role PVEAuditor, PVEVMAdmin, PVEDatastoreUser, PVESDNUser
New-ProxmoxApiToken automation@pve deploy -SaveAs lab-deploy |
    Grant-ProxmoxPermission -Role PVEAuditor, PVEVMAdmin, PVEDatastoreUser, PVESDNUser

Connect-ProxmoxServer -CredentialName lab-deploy
```

To create the first token by hand in the web UI, see [Tests/TESTING.md](../Tests/TESTING.md).
