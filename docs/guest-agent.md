# QEMU guest agent

Proxmox learns a VM's IP addresses, and can shut it down cleanly, through the QEMU guest agent: a small service running inside the guest. `Get-ProxmoxVM` uses it to fill in `IPAddresses` and the `IPAddress` column.

Three things are needed:

1. The agent installed and running inside the guest.
2. The agent enabled in the VM's Proxmox options.
3. A full power cycle from Proxmox after enabling it. Enabling the option adds a virtual serial device, which only appears when the VM is started again from Proxmox. A reboot from inside the guest isn't enough.

Until all three are done, `IPAddresses` is empty. `Get-ProxmoxVM` doesn't report this as an error.

## Enable the agent in Proxmox

For a new VM, pass `-QemuGuestAgent`:

```powershell
New-ProxmoxVM -Name web01 -MemoryStartupBytes 4GB -QemuGuestAgent -Wait
```

For an existing VM, enable it, then shut the VM down and start it again from Proxmox:

```powershell
Set-ProxmoxVM -VMId 101 -QemuGuestAgent $true
Stop-ProxmoxVM -VMId 101 -Shutdown -Wait
Start-ProxmoxVM -VMId 101 -Wait
```

In the web UI, the same setting is under **VM → Options → QEMU Guest Agent**.

Check the setting with `(Get-ProxmoxVM -VMId 101).QemuGuestAgent`.

## Install the agent in a Linux guest

Debian and Ubuntu:

```bash
sudo apt install qemu-guest-agent
sudo systemctl enable --now qemu-guest-agent
```

RHEL, Rocky, AlmaLinux, and Fedora:

```bash
sudo dnf install qemu-guest-agent
sudo systemctl enable --now qemu-guest-agent
```

Many cloud images include the agent already. For cloud-init VMs, you can install it on first boot with a cloud-init `packages` entry.

## Install the agent in a Windows guest

The Windows agent ships on the VirtIO drivers ISO, together with the drivers Windows needs for VirtIO disks and network cards.

1. Download the stable `virtio-win.iso` from the [Fedora VirtIO project](https://fedorapeople.org/groups/virt/virtio-win/direct-downloads/stable-virtio/virtio-win.iso).
2. Get it onto an ISO storage in Proxmox. `Save-ProxmoxISO` has the node download it directly, which needs extra permissions (see [permissions.md](permissions.md)); otherwise upload it under **Datacenter → *node* → local → ISO Images → Upload**.

   ```powershell
   Save-ProxmoxISO -Uri https://fedorapeople.org/groups/virt/virtio-win/direct-downloads/stable-virtio/virtio-win.iso
   ```

   Check that it's visible:

   ```powershell
   Get-ProxmoxISO -Storage local -Name virtio
   ```

3. Attach it to the VM:

   ```powershell
   Add-ProxmoxVMDvdDrive -VMId 101 -Path local:iso/virtio-win.iso
   ```
4. In Windows, open the CD and run **`virtio-win-guest-tools.exe`**. This installs the VirtIO drivers and the QEMU Guest Agent service. To install only the agent, run `guest-agent\qemu-ga-x86_64.msi`.
5. Check that the service is running:

   ```powershell
   Get-Service QEMU-GA
   ```

Windows' automatic `169.254.x.x` and `fe80::` addresses are filtered out of `IPAddresses`.

## What else the agent enables

Besides IP addresses, PSProxmox uses the agent to run programs and read details inside the guest:

```powershell
Invoke-ProxmoxVMGuestCommand -VMId 101 -Command uname, -a          # run a program, get its output and exit code
Get-ProxmoxVMGuestInfo -VMId 101                                     # OS, host name, file systems, users
```

See [Guest agent](commands.md#guest-agent) in the command reference.

## Permissions

Reading guest information needs `VM.GuestAgent.Audit` on Proxmox VE 9, or `VM.Monitor` on Proxmox VE 8, on the VM. On Proxmox VE 9, both `PVEAuditor` and `PVEVMAdmin` include it. See [permissions.md](permissions.md).

## Troubleshooting

Run `Get-ProxmoxVM` with `-Verbose` to see why a VM has no IP addresses:

```powershell
Get-ProxmoxVM -VMId 101 -Verbose
```

| Message | Fix |
| --- | --- |
| *(no message, VM stopped)* | IP addresses are only available while the VM is running. |
| *(no message, `QemuGuestAgent` is `False`)* | Run `Set-ProxmoxVM -QemuGuestAgent $true`, then power cycle the VM. |
| `No QEMU guest agent configured` | Same as above. |
| `QEMU guest agent is not running` | Install and start the agent inside the guest. If you just enabled the option, shut the VM down and start it from Proxmox. |
| `Permission check failed` | Grant the token `VM.GuestAgent.Audit` (VE 9) or `VM.Monitor` (VE 8), for example through `PVEVMAdmin`. |
| Agent works, but an address is missing | Only addresses on the VM's own network cards are listed, matched by MAC address. Addresses on bridges or containers inside the guest, such as Docker's `docker0`, are left out on purpose. |
