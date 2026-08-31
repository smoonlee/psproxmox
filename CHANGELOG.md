# Changelog

All notable changes to PSProxmox will be documented in this file.

This project follows semantic versioning while it is pre-1.0: minor versions may introduce MVP-level command changes, and patch versions should remain compatible bug fixes.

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
