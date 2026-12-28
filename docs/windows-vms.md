# Windows VMs

This page covers creating Windows and Windows Server VMs with `New-ProxmoxVM`.

## Before you start

Upload two ISOs to an ISO storage such as `local`:

- **Windows installation media**, for example `Win11_English_x64.iso` or a Windows Server ISO.
- **VirtIO drivers**, the stable `virtio-win.iso` from the [Fedora VirtIO project](https://fedorapeople.org/groups/virt/virtio-win/direct-downloads/stable-virtio/virtio-win.iso). Windows has no built-in drivers for VirtIO disks and network cards, which are the fastest options in Proxmox.

The VirtIO ISO can be downloaded straight onto Proxmox. This needs permissions beyond `PVEVMAdmin`; see [permissions.md](permissions.md).

```powershell
Save-ProxmoxISO -Uri https://fedorapeople.org/groups/virt/virtio-win/direct-downloads/stable-virtio/virtio-win.iso -PassThru
Get-ProxmoxISO -Storage local | Select-Object volid
```

## Create the VM

```powershell
New-ProxmoxVM -Name win01 `
    -ProcessorCount 4 -MemoryStartupBytes 8GB `
    -Storage local-lvm -NewVHDSizeBytes 80GB -Discard `
    -OperatingSystem win11 `
    -Iso 'local:iso/Win11_English_x64.iso', 'local:iso/virtio-win.iso' `
    -QemuGuestAgent -Wait
```

| Setting | Why |
| --- | --- |
| `-OperatingSystem win11` | Tells Proxmox to apply Windows-friendly defaults. Use `win11` for Windows 11 and Windows Server 2022 and 2025, and `win10` for Windows 10 and Windows Server 2016 and 2019. |
| `-Storage local-lvm` | Where the disk goes, and also the EFI disk and TPM state, which Windows 11 needs. Use storage that supports snapshots, such as LVM-thin, if you want to use `Checkpoint-ProxmoxVM`. |
| `-NewVHDSizeBytes 80GB` | Windows 11 requires at least 64 GB. |
| Two `-Iso` values | The Windows ISO goes on `ide2` and the VM boots from it; the VirtIO drivers go on `ide0` so setup can load them. After setup, the VM boots from its disk. |
| `-QemuGuestAgent` | Lets Proxmox read the VM's IP addresses and shut it down cleanly once the agent is installed. See [QEMU guest agent](guest-agent.md). |

### Windows 11 defaults

With `-OperatingSystem win11`, `New-ProxmoxVM` meets the Windows 11 requirements by default:

| Setting | Default for `win11` | Override with |
| --- | --- | --- |
| Firmware | UEFI (`-Firmware OVMF`) | `-Firmware SeaBIOS` |
| Machine type | `q35` | `-Machine` |
| Secure Boot | On, with Microsoft keys enrolled | `-SecureBoot:$false` |
| TPM | 2.0 | `-TpmVersion v1.2` |

Secure Boot and the TPM need `-Storage`. Without it, the VM is created without them and a warning is shown.

For older Windows versions, add them yourself if needed:

```powershell
New-ProxmoxVM -Name srv2019 -OperatingSystem win10 -Firmware OVMF -Machine q35 -SecureBoot -TpmVersion v2.0 -Storage local-lvm ...
```

### Without VirtIO drivers

To install without loading drivers, use devices Windows supports natively. They're slower than VirtIO:

```powershell
New-ProxmoxVM -Name win01 -OperatingSystem win11 -Storage local-lvm -NewVHDSizeBytes 80GB `
    -DiskInterface SATA -NetworkModel E1000E -Iso 'local:iso/Win11_English_x64.iso' -Wait
```

## Install Windows

1. Start the VM and open its console in Proxmox:

   ```powershell
   Start-ProxmoxVM -VMId <id> -Wait
   ```

2. When setup asks where to install Windows and shows no disks, choose **Load driver** and browse to the VirtIO CD:
   - Disk: `vioscsi\<windows version>\amd64`
   - Network, optional during setup: `NetKVM\<windows version>\amd64`
3. Finish setup, then run **`virtio-win-guest-tools.exe`** from the VirtIO CD to install the remaining drivers and the QEMU guest agent.
4. Once the agent is running, the VM's IP address appears:

   ```powershell
   Get-ProxmoxVM -VMId <id>
   ```

## After installing

Eject or remove the installation media:

```powershell
Get-ProxmoxVMDvdDrive -VMId <id> | Set-ProxmoxVMDvdDrive -Path $null      # eject
Get-ProxmoxVMDvdDrive -VMId <id> | Remove-ProxmoxVMDvdDrive -Confirm:$false  # or remove the drives
```

Take a snapshot of the clean install:

```powershell
Checkpoint-ProxmoxVM -VMId <id> -SnapshotName clean-install -Notes 'Fresh Windows install'
```

Or, after running Sysprep and shutting down, turn it into a template to clone new Windows VMs from:

```powershell
ConvertTo-ProxmoxVMTemplate -VMId <id> -Wait
New-ProxmoxVM -TemplateVMId <id> -Name win02 -FullClone -Storage local-lvm -Start
```