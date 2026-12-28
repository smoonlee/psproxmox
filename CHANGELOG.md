# Changelog

All notable changes to PSProxmox will be documented in this file.

This project follows semantic versioning: breaking changes only in major versions, new commands and parameters in minor versions, and compatible bug fixes in patch versions.

## [Unreleased]

## [1.0.0] - 2026-12-28

### Changed

- **Breaking:** `Get-ProxmoxVM` now returns `PSProxmox.VM` objects modelled on Hyper-V's `Get-VM`, with memory in bytes, `ProcessorCount`, `DynamicMemoryEnabled`, `Notes`, `AutomaticStartAction`, `NetworkAdapters`, and more. They display as a `Get-VM`-style table. `Get-ProxmoxVM -VMId` previously returned the raw VM configuration; that's now in the `Configuration` property.
- `Get-ProxmoxVM` gained `-Name` with wildcard support, accepts multiple `-VMId` values and pipeline input, and returns only QEMU VMs (it previously included LXC containers). `PSProxmox.VM` objects include `IPAddresses` from the QEMU guest agent, per NIC and for the VM, and the default table shows the primary IP address. VM details now come from each VM's configuration and live status rather than the cluster resource cache, which lags by several seconds and can briefly show a deleted VM's name for a reused VMId.
- VM commands now take `-Node` and `-Connection` from piped objects, so `Get-ProxmoxVM | Stop-ProxmoxVM` acts on each VM on its own node.
- `New-ProxmoxVM` accepts Hyper-V style `-MemoryStartupBytes`, `-NewVHDSizeBytes` (alias of the new `-DiskSizeBytes`), `-SwitchName` (alias of `-Bridge`), and `-Notes` (alias of `-Description`), plus `-Tag`. Specifying more than one memory or disk size parameter is now an error.
- `New-ProxmoxVM -Firmware OVMF` now adds an EFI disk when `-Storage` is given, so UEFI settings persist.
- `Get-ProxmoxCredential` returns `PSProxmox.SavedCredential` objects showing each credential's saved server, port, default node, and certificate setting, instead of raw `SecretInformation` objects.
- **Breaking:** `Get-ProxmoxNode` returns `PSProxmox.Node` objects modelled on Hyper-V's `Get-VMHost`, with `Name`, `Status`, `CPUUsage`, `LogicalProcessorCount`, `MemoryCapacity`, `MemoryUsed`, and `Uptime`, shown as a table. A `Node` alias property keeps `.node` and piping into `Get-ProxmoxVM` working; other raw API properties are no longer included.
- `New-ProxmoxVM -Iso` accepts several ISOs (on `ide2`, then `ide0` and `ide1`), and a new VM now boots from the first ISO and then its disk, instead of only the ISO. When cloning, `-Iso` no longer changes the template's boot order.
- `New-ProxmoxVM -OperatingSystem win11` defaults to UEFI, the q35 machine type, Secure Boot, and TPM 2.0.
- `New-ProxmoxVM -VMId` is no longer accepted from the pipeline; only the last piped object was ever created.
- `PSProxmox.VM` objects include `HardDrives` and `DVDDrives`, and `State` can be `Paused`.
- CPU usage percentages round halves up, matching the Proxmox web UI.
- Password sessions now log in again before the two-hour ticket expires, and once more if a request is rejected with 401, so long-running scripts keep working.
- **Breaking:** `Get-ProxmoxTask` without `-UPID` now lists recent tasks, and both forms return `PSProxmox.Task` objects with `Status` (`Running`, `OK`, `Warning`, or `Failed`), `ExitStatus`, `StartTime`, `EndTime`, and `Duration` instead of the raw API response.
- Task commands read the node from the UPID, so `-Node` is rarely needed.
- `-Wait` on every command, and `Wait-ProxmoxTask`, treat tasks that finish with `WARNINGS: n` as successful and show the warnings, instead of throwing.
- `Add-ProxmoxVMHardDiskDrive` and `Remove-ProxmoxVMHardDiskDrive` change the VM configuration as a task, so slow disk allocation no longer fails with HTTP 596 from the Proxmox proxy.
- `New-ProxmoxVM -SshPublicKey` sends keys percent-encoded, as Proxmox expects.
- **Breaking:** `Set-ProxmoxVMNetworkAdapter` now changes only the settings you pass and keeps the MAC address and unmanaged options such as `queues`; it previously reset everything else to defaults. `-Bridge` and `-Model` no longer have defaults, and it fails if the adapter doesn't exist.
- Container network adapter objects include `Index`, `IPv6Address`, `IPv6Gateway`, `Mtu`, `RateLimitMbps`, `LinkDown`, `VMId`, `Node`, and `Connection`.
- `Get-ProxmoxVMSnapshot` and `Get-ProxmoxContainerSnapshot` share their snapshot listing code.
- Read requests retry up to twice when a busy node's proxy returns HTTP 502, 503, 504, or 596, so waiting on a task no longer fails because one status check was dropped. Changes are never retried.

### Added

- `Set-ProxmoxVM`, modelled on Hyper-V's `Set-VM`: `-ProcessorCount`, `-MemoryStartupBytes`, `-MemoryMinimumBytes`, `-DynamicMemory`, `-StaticMemory`, `-NewVMName`, `-Notes`, `-AutomaticStartAction`, `-Tag`, and `-PassThru`.
- Saved credentials can remember their connection settings. `Save-ProxmoxCredential` accepts `-Server`, `-Port`, `-DefaultNode`, and `-SkipCertificateCheck`, stored as vault metadata; the new `Set-ProxmoxCredential` changes them without re-entering the secret; and `Connect-ProxmoxServer -CredentialName` uses them, so `-Server` is optional there.
- `docs/hyper-v.md`, mapping Hyper-V commands, parameters, and properties to PSProxmox.
- `docs/guest-agent.md` (installing the QEMU guest agent on Linux and Windows) and `docs/windows-vms.md` (creating Windows VMs).
- `New-ProxmoxVM -SecureBoot` and `-TpmVersion` for Windows 11 and other UEFI guests, and `Set-ProxmoxVM -QemuGuestAgent`.
- Snapshot commands modelled on Hyper-V's: `Checkpoint-ProxmoxVM`, `Get-ProxmoxVMSnapshot`, `Restore-ProxmoxVMSnapshot`, and `Remove-ProxmoxVMSnapshot`.
- Hard disk commands: `Get-ProxmoxVMHardDiskDrive`, `Add-ProxmoxVMHardDiskDrive`, `Resize-ProxmoxVMHardDiskDrive`, and `Remove-ProxmoxVMHardDiskDrive`.
- DVD drive commands: `Get-ProxmoxVMDvdDrive`, `Add-ProxmoxVMDvdDrive`, `Set-ProxmoxVMDvdDrive`, and `Remove-ProxmoxVMDvdDrive`.
- Power and migration commands: `Suspend-ProxmoxVM`, `Resume-ProxmoxVM`, `Save-ProxmoxVM`, and `Move-ProxmoxVM`.
- `Get-ProxmoxNetworkBridge` adds `MacAddresses` and `VMNetworkAdapters`: the VM and container network cards connected to each bridge, with their MAC address and VLAN.
- Task history: `Get-ProxmoxTask` filters by `-VMId`, `-Type`, `-Failed`, `-Running`, `-Since`, and `-Limit`; and `Stop-ProxmoxTask` stops a running task.
- `Move-ProxmoxVMStorage`, modelled on Hyper-V's `Move-VMStorage`, moves a VM's disks to another storage.
- `ConvertTo-ProxmoxVMTemplate` turns a VM into a template for `New-ProxmoxVM -TemplateVMId`.
- `Save-ProxmoxISO` downloads an ISO from a URL straight onto Proxmox storage, with optional checksum verification; `Remove-ProxmoxISO` deletes one.
- `Set-ProxmoxVM` cloud-init settings: `-CloudInitUser`, `-CloudInitPassword`, `-IPAddress`, `-Gateway`, `-NameServer`, `-SearchDomain`, and `-SshPublicKey`.
- Backups: `Backup-ProxmoxVM`, `Get-ProxmoxBackup`, `Restore-ProxmoxBackup`, and `Remove-ProxmoxBackup`, for VMs and containers.
- LXC containers: `Get-`, `New-`, `Set-`, `Start-`, `Stop-`, `Restart-`, and `Remove-ProxmoxContainer`, plus `Get-ProxmoxContainerTemplate` and `Save-ProxmoxContainerTemplate`.
- Access management: `Get-`, `New-`, and `Remove-ProxmoxUser`; `Get-`, `New-`, and `Remove-ProxmoxApiToken`, where `New-ProxmoxApiToken -SaveAs` stores the token in a vault with the connection's settings; `Get-ProxmoxRole`; and `Get-`, `Grant-`, and `Revoke-ProxmoxPermission`.
- `docs/permissions.md`, listing the privileges and roles each area needs.
- `tools/New-ProxmoxHyperVLab.ps1` creates a Hyper-V VM for a nested Proxmox VE lab host: 4 processors with virtualization extensions exposed, 4 GB of static memory, MAC address spoofing, and the downloaded and checksum-verified Proxmox VE ISO. `-Cluster` builds unattended install ISOs in WSL, then creates, installs, and clusters `pve-lab-01` and `pve-lab-02` (or `-NodeCount` nodes), each with management, VM traffic, and HA sync networks.
- More `Set-ProxmoxVM` settings, modelled on Hyper-V's `Set-VMProcessor` and `Set-VMFirmware`: `-CpuType`, `-BootOrder`, `-Firmware` (adds an EFI disk on `-Storage` when switching to OVMF), `-Machine`, and `-OperatingSystem`.
- Groups: `Get-`, `New-`, and `Remove-ProxmoxGroup`, `Add-` and `Remove-ProxmoxGroupMember`; and `Set-ProxmoxUser` to change a user's password, name, email, comment, groups, expiry, and enabled state.
- `Send-ProxmoxISO` uploads a local ISO file to Proxmox storage.
- `Connect-ProxmoxVM` and `Connect-ProxmoxContainer` open the noVNC or xterm.js console in your browser, like Hyper-V's Virtual Machine Connection.
- Guest agent commands: `Invoke-ProxmoxVMGuestCommand` runs a command inside a VM and returns its exit code and output, like `Invoke-Command -VMName`; `Get-ProxmoxVMGuestInfo` returns the guest's operating system, host name, kernel, agent version, signed-in users, and file systems.
- `Measure-ProxmoxVM` and `Measure-ProxmoxContainer` summarize CPU, memory, network, and disk usage over an hour, day, week, month, or year, like Hyper-V's `Measure-VM`.
- Scheduled backup jobs: `Get-`, `New-`, `Set-`, and `Remove-ProxmoxBackupJob`; and `Invoke-ProxmoxBackupPrune`, which removes old backups by retention rules and previews them with `-WhatIf`.
- Container parity: snapshots (`Checkpoint-ProxmoxContainer`, `Get-`, `Restore-`, `Remove-ProxmoxContainerSnapshot`); network adapters (`Get-`, `Add-`, `Set-`, `Remove-ProxmoxContainerNetworkAdapter`, where Set keeps the MAC address); mount points and disks (`Get-`, `Add-`, `Remove-ProxmoxContainerMountPoint`, `Resize-ProxmoxContainerDisk`); `Move-ProxmoxContainer`, `Move-ProxmoxContainerStorage`, `Copy-ProxmoxContainer`, and `ConvertTo-ProxmoxContainerTemplate`; and `docs/containers.md`.
- `Unlock-ProxmoxVM` and `Unlock-ProxmoxContainer` remove locks left by crashed tasks.
- Firewall: `Get-`, `New-`, `Set-`, `Remove-ProxmoxFirewallRule`; `Get-` and `Set-ProxmoxFirewallOption`; `Get-`, `New-`, `Remove-ProxmoxFirewallIPSet` with `Add-` and `Remove-ProxmoxFirewallIPSetEntry`; and `Get-`, `New-`, `Remove-ProxmoxFirewallGroup`, at cluster, node, VM, and container level; and `docs/firewall.md`.
- Host management: `New-`, `Set-`, `Remove-ProxmoxStorage`; `Get-ProxmoxNetworkInterface`, `New-ProxmoxNetworkBridge`, `New-ProxmoxNetworkVlan`, `Remove-ProxmoxNetworkInterface`, `Submit-` and `Undo-ProxmoxNetworkChange`; `Restart-` and `Stop-ProxmoxNode`; `Get-ProxmoxClusterStatus`, `Get-ProxmoxVersion`, and `Get-ProxmoxNodeUpdate`; and `docs/host.md`.
- Cluster features: resource pools (`Get-`, `New-`, `Remove-ProxmoxPool`, `Add-` and `Remove-ProxmoxPoolMember`); high availability (`Get-`, `Add-`, `Set-`, `Remove-ProxmoxHAResource`, `Get-ProxmoxHAStatus`); replication (`Get-`, `New-`, `Remove-ProxmoxReplicationJob`); and SDN (`Get-`, `New-`, `Remove-ProxmoxSdnZone` and `-ProxmoxSdnVnet`, `Submit-ProxmoxSdnChange`); and `docs/cluster.md`.
- Table views for backup jobs, usage measurements, groups, prune results, container snapshots, network adapters, and mount points, firewall rules, IP sets, and security groups, storage and network configuration, cluster status, versions, updates, pools, HA resources, replication jobs, and SDN zones and VNets.
- Table views for nodes, network bridges, disks, DVD drives, snapshots, tasks, backups, containers, container templates, users, API tokens, roles, and permissions.
- Comment-based help for every command, enforced by `Tests/Help.Tests.ps1`.
- PSScriptAnalyzer linting in CI, with `PSScriptAnalyzerSettings.psd1`.
- Opt-in integration tests that create, change, and delete a VM, its disks, DVD drives, and snapshots, and exercise its power commands (`PSPROXMOX_TEST_ALLOW_WRITE=true`).
- Opt-in, read-only integration tests in `Tests/Integration`, with an API token setup guide in `Tests/TESTING.md`.
- Unit tests for connections, the API request layer, login, VM lifecycle and creation, VM network adapters, discovery, and task polling.
- Documentation: a command reference (`docs/commands.md`), an architecture guide (`docs/architecture.md`), and an architecture diagram in the README.

### Fixed

- `New-ProxmoxVM -TemplateVMId` no longer overwrites the template's CPU, memory, firmware, SCSI controller, and NIC with defaults; only explicitly passed settings are applied to the clone. Disk parameters, which would have replaced the cloned disk, can no longer be combined with `-TemplateVMId`.
- `New-ProxmoxVM -TemplateVMId` without `-Wait` now waits for the clone before applying settings or starting the VM, instead of failing because the VM is locked.
- `New-ProxmoxVM -DiskGB` no longer fails when `-DiskFormat` is omitted.
- `Get-ProxmoxVMNetworkAdapter` now returns adapters for every VM piped in, not just the last one.
- `Get-ProxmoxConnection | Disconnect-ProxmoxServer` no longer fails with "Collection was modified".
- `Connect-ProxmoxServer -CredentialName` now works with API tokens saved in SecretStore, which returns hashtable values as `SecureString`.
- API token secrets are now redacted from `Invoke-ProxmoxApiRequest` error messages.
- API token authentication no longer fails on PowerShell 7 with "The format of value 'PVEAPIToken=…' is invalid"; requests now skip .NET `Authorization` header validation.
- `Remove-ProxmoxCredential` no longer prompts for a vault; it finds the vault that holds the credential.

## [0.2.2] - 2026-08-31

### Fixed

- Changed the GitHub Release zip layout so it expands into the standard PowerShell module path shape: `PSProxmox/<version>/`.
- Strengthened release validation to import the module by name from an extracted zip through `PSModulePath`, matching a normal manual install.
- Added the PR metadata permission required by the release label gate.
- Added release install guidance for validating exported commands with `Get-Command -Module PSProxmox`.

## [0.2.1] - 2026-08-31

### Fixed

- Hardened module export loading so packaged modules fail clearly if the `Public` command directory is missing.
- Added tests that assert exported commands appear in `Get-Module PSProxmox` metadata and `Test-ModuleManifest`.
- Added release package validation so GitHub Release artifacts are imported from the zip before publishing and must expose public commands.

## [0.2.0] - 2026-08-31

### Added

- Node, storage, ISO, and bridge discovery commands:
  - `Get-ProxmoxNode`
  - `Get-ProxmoxStorage`
  - `Get-ProxmoxISO`
  - `Get-ProxmoxNetworkBridge`
- Expanded `New-ProxmoxVM` for practical VM creation:
  - disk storage and size options
  - disk bus selection
  - disk format, SSD, and discard options
  - ISO attachment and default ISO boot order
  - BIOS/UEFI firmware selection
  - machine type, OS type, SCSI controller, and QEMU guest agent settings
  - cloud-init drive, user, password, IP, DNS, search domain, and SSH key settings
  - template clone support with optional full clone
- Explicit VMID availability validation when `-VMId` is supplied.

## [0.1.0] - 2026-08-31

### Added

- Initial PowerShell module scaffold with `Public`, `Private`, `Tests`, and GitHub Actions structure.
- Module manifest and loader for `PSProxmox`.
- Proxmox connection objects with multi-server support and `-Connection` endpoint selection.
- API token and username/password authentication paths.
- SecretManagement-backed credential commands:
  - `Save-ProxmoxCredential`
  - `Get-ProxmoxCredential`
  - `Remove-ProxmoxCredential`
- Core private API invocation helpers.
- Task and UPID helper commands:
  - `Get-ProxmoxTask`
  - `Wait-ProxmoxTask`
- VM lifecycle commands:
  - `Get-ProxmoxVM`
  - `New-ProxmoxVM`
  - `Start-ProxmoxVM`
  - `Stop-ProxmoxVM`
  - `Restart-ProxmoxVM`
  - `Remove-ProxmoxVM`
- Optional VMID auto-allocation in `New-ProxmoxVM` using Proxmox `/cluster/nextid` first, with `/cluster/resources` max VMID plus one fallback.
- VM network adapter and VLAN support in `New-ProxmoxVM`.
- VM NIC management commands:
  - `Get-ProxmoxVMNetworkAdapter`
  - `Add-ProxmoxVMNetworkAdapter`
  - `Set-ProxmoxVMNetworkAdapter`
  - `Remove-ProxmoxVMNetworkAdapter`
- Initial README usage examples.
- Initial Pester tests for module exports, connection objects, NIC formatting/parsing, and VMID allocation fallback behavior.
