# Coming from Hyper-V

PSProxmox's VM commands follow the Hyper-V module's names, parameters, and output so that Hyper-V scripts and habits carry over. This page maps one to the other and lists where Proxmox works differently.

## Commands

| Hyper-V | PSProxmox |
| --- | --- |
| `Get-VM` | `Get-ProxmoxVM` |
| `New-VM` | `New-ProxmoxVM` |
| `Set-VM` | `Set-ProxmoxVM` |
| `Start-VM` / `Stop-VM` / `Restart-VM` | `Start-ProxmoxVM` / `Stop-ProxmoxVM` / `Restart-ProxmoxVM` |
| `Suspend-VM` / `Resume-VM` / `Save-VM` | `Suspend-ProxmoxVM` / `Resume-ProxmoxVM` / `Save-ProxmoxVM` |
| `Move-VM` | `Move-ProxmoxVM` (`-DestinationHost` and `-IncludeStorage` work as in Hyper-V) |
| `Move-VMStorage` | `Move-ProxmoxVMStorage` |
| `Export-VM` / `Import-VM` | `Backup-ProxmoxVM` / `Restore-ProxmoxBackup` |
| `Remove-VM` | `Remove-ProxmoxVM` (also deletes the VM's disks) |
| `Checkpoint-VM`, `Get-`/`Restore-`/`Remove-VMSnapshot` | `Checkpoint-ProxmoxVM`, `Get-`/`Restore-`/`Remove-ProxmoxVMSnapshot` |
| `Get-`/`Add-`/`Remove-VMHardDiskDrive`, `Resize-VHD` | `Get-`/`Add-`/`Remove-ProxmoxVMHardDiskDrive`, `Resize-ProxmoxVMHardDiskDrive` |
| `Get-`/`Add-`/`Set-`/`Remove-VMDvdDrive` | `Get-`/`Add-`/`Set-`/`Remove-ProxmoxVMDvdDrive` |
| `Get-VMNetworkAdapter` / `Add-` / `Set-` / `Remove-` | `Get-ProxmoxVMNetworkAdapter` / `Add-` / `Set-` / `Remove-` |
| `Get-VMSwitch` | `Get-ProxmoxNetworkBridge`, which also lists the MAC addresses of the guest network cards on each bridge |
| `Get-VMHost` | `Get-ProxmoxNode` |
| Virtual Machine Connection (`vmconnect`) | `Connect-ProxmoxVM` |
| `Invoke-Command -VMName` (PowerShell Direct) | `Invoke-ProxmoxVMGuestCommand` (through the QEMU guest agent) |
| `Measure-VM` | `Measure-ProxmoxVM` |
| `Set-VMProcessor`, `Set-VMFirmware` | `Set-ProxmoxVM -CpuType`, `-BootOrder`, `-Firmware` |
| `Get-VMHost` networking (`Get-NetAdapter` on the host) | `Get-ProxmoxNetworkInterface`, `New-ProxmoxNetworkBridge`, `Submit-ProxmoxNetworkChange` (see [host.md](host.md)) |
| `NetSecurity` commands (`Get-NetFirewallRule`, `New-NetFirewallRule`) | `Get-`/`New-`/`Set-`/`Remove-ProxmoxFirewallRule` (see [firewall.md](firewall.md)) |
| Failover Clustering (`Add-ClusterVirtualMachineRole`) | `Add-ProxmoxHAResource` (see [cluster.md](cluster.md)) |
| Hyper-V Replica (`Enable-VMReplication`) | `New-ProxmoxReplicationJob` |
| `-ComputerName` | `-Connection` (which server or cluster) and `-Node` (which host) |

Pipelines work the same way:

```powershell
# Hyper-V
Get-VM web* | Set-VM -ProcessorCount 4 -Passthru | Start-VM

# PSProxmox
Get-ProxmoxVM web* | Set-ProxmoxVM -ProcessorCount 4 -PassThru | Start-ProxmoxVM
```

## Get-VM → Get-ProxmoxVM

| Hyper-V | PSProxmox | Notes |
| --- | --- | --- |
| `-Name` (wildcards) | `-Name` (wildcards) | Same errors: an exact name that isn't found writes an error, and an unmatched wildcard returns nothing. |
| `-Id` (GUID) | `-VMId` (integer) | Proxmox identifies VMs by a numeric ID; names aren't required to be unique. |

The default table has the same columns as `Get-VM`, with `State` first, the primary `IPAddress` added, and `VMId` and `Node` in place of `Status` and `Version`:

```text
State   VMId Name      CPUUsage(%) MemoryAssigned(M) Uptime   IPAddress  Node
```

| `VirtualMachine` property | `PSProxmox.VM` property |
| --- | --- |
| `Name`, `State`, `CPUUsage`, `Uptime` | Same |
| `ProcessorCount` | Same (sockets × cores) |
| `MemoryAssigned`, `MemoryStartup`, `MemoryMinimum`, `MemoryMaximum` | Same, in bytes |
| `DynamicMemoryEnabled` | Same (Proxmox ballooning) |
| `AutomaticStartAction` | Same; `Start` or `Nothing` |
| `Notes` | Same |
| `NetworkAdapters` | Same idea; `PSProxmox.VMNetworkAdapter` objects, each with `IPAddresses` |
| `NetworkAdapters.IPAddresses` | Also on the VM as `IPAddresses`. Hyper-V gets these from integration services; Proxmox needs the [QEMU guest agent](guest-agent.md) installed and enabled. |
| `HardDrives`, `DVDDrives` | Same |
| `Generation` | `Firmware`: `SeaBIOS` ≈ generation 1, `OVMF` ≈ generation 2 |
| `ComputerName` | `Node` |
| `Id` | `VMId` |
| | `Tags`, `IsTemplate`, `QemuGuestAgent`, `OperatingSystem`, `Machine`, `Lock`, `Configuration` |

`State` values are Proxmox's: `Running`, `Paused`, or `Stopped` rather than Hyper-V's `Off`.

## New-VM → New-ProxmoxVM

| Hyper-V | PSProxmox | Notes |
| --- | --- | --- |
| `-Name` | `-Name` | |
| `-MemoryStartupBytes 4GB` | `-MemoryStartupBytes 4GB` | `-MemoryMB` and `-MemoryGB` also work. |
| `-NewVHDSizeBytes 64GB` | `-NewVHDSizeBytes 64GB` | Alias of `-DiskSizeBytes`. Also needs `-Storage`, which plays the role of `-NewVHDPath`. |
| `-SwitchName` | `-SwitchName` | Alias of `-Bridge`, for example `vmbr0`. |
| `-Generation 2` | `-Firmware OVMF` | Adds an EFI disk when `-Storage` is given. Add `-SecureBoot` and `-TpmVersion v2.0` as needed, or use `-OperatingSystem win11`, which defaults to all of them. |
| `-NoVHD` | *(default)* | No disk is created unless you give a size. |
| `-Path` | `-Storage` | Proxmox places VM files on a storage, not a folder. |
| `-BootDevice` | `-Iso`, `-BootOrder` | |
| `-ComputerName` | `-Node` | |
| | `-ProcessorCount`, cloud-init, VLANs, `-TemplateVMId` (clone) | Things `New-VM` leaves to other cmdlets. |

`New-VM` returns the new VM. `New-ProxmoxVM` returns a creation result (`VMId`, `Node`, `UPID`, and `Task` with `-Wait`) because Proxmox creates VMs asynchronously. Pipe it to `Get-ProxmoxVM` for the VM object:

```powershell
New-ProxmoxVM -Name web01 -MemoryStartupBytes 4GB -Storage local-lvm -NewVHDSizeBytes 64GB -SwitchName vmbr0 -Wait |
    Get-ProxmoxVM
```

## Set-VM → Set-ProxmoxVM

| Hyper-V | PSProxmox | Notes |
| --- | --- | --- |
| `-Name` / `-VM` | `-VMId`, or pipe VM objects | |
| `-ProcessorCount` | `-ProcessorCount` | Sets one socket with that many cores. |
| `-MemoryStartupBytes` | `-MemoryStartupBytes` | |
| `-DynamicMemory` | `-DynamicMemory` | Requires `-MemoryMinimumBytes`. |
| `-MemoryMinimumBytes` | `-MemoryMinimumBytes` | The balloon floor. |
| `-MemoryMaximumBytes` | `-MemoryStartupBytes` | In Proxmox the configured memory is also the maximum. |
| `-StaticMemory` | `-StaticMemory` | |
| `-NewVMName` | `-NewVMName` | |
| `-Notes` | `-Notes` | |
| `-AutomaticStartAction` | `-AutomaticStartAction` | `Start` or `Nothing`; `StartIfRunning` isn't available in Proxmox. |
| `-Passthru` | `-PassThru` | |
| | `-Tag` | Proxmox tags. |

Hyper-V refuses some changes, such as static memory, while a VM is running. Proxmox accepts them and keeps them pending until the VM restarts unless hotplug is enabled for that setting.

## Differences in the device commands

- **Identifying devices:** Hyper-V uses `-ControllerNumber` and `-ControllerLocation`. Proxmox has one controller per bus type, so PSProxmox uses `-ControllerType` (`SCSI`, `VirtIO`, `SATA`, `IDE`) and `-ControllerLocation`.
- **Creating disks:** Hyper-V creates a VHDX with `New-VHD`, then attaches it with `Add-VMHardDiskDrive -Path`. `Add-ProxmoxVMHardDiskDrive -Storage -SizeBytes` does both.
- **Removing disks:** Both keep the data by default. In Proxmox the volume remains listed on the VM as an unused disk; `-DeleteDisk` deletes it.
- **Shrinking disks:** Proxmox can only grow disks, so `Resize-ProxmoxVMHardDiskDrive` can't shrink them.
- **Snapshots:** Snapshots need storage that supports them, and they don't capture the VM's notes. See [VM snapshots](commands.md#vm-snapshots).
- **Templates:** Hyper-V has no templates. In Proxmox, `ConvertTo-ProxmoxVMTemplate` turns a VM into one, and `New-ProxmoxVM -TemplateVMId` clones it.
