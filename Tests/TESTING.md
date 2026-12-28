# Testing PSProxmox

PSProxmox has two test suites:

| Suite | Location | Needs a Proxmox host | Runs in CI |
| --- | --- | --- | --- |
| Unit | `Tests/*.Tests.ps1` | No (API calls are mocked) | Yes |
| Integration | `Tests/Integration/` | Yes | No (skipped unless configured) |

Both suites use Pester 5. Windows ships with Pester 3.4, which cannot run these tests, so install the current version first:

```powershell
Install-Module Pester -Scope CurrentUser -Force -SkipPublisherCheck
```

## Unit tests

```powershell
Invoke-Pester -Path ./Tests -ExcludeTagFilter Integration
```

| File | Covers |
| --- | --- |
| `PSProxmox.Tests.ps1` | Module exports, credential handling, formatting helpers, VMID allocation |
| `Connection.Tests.ps1` | Connecting, default and named connections, disconnecting, node resolution |
| `ApiRequest.Tests.ps1` | Auth headers, URI and body encoding, ticket login and renewal |
| `VM.Tests.ps1` | VM power commands, pipeline binding, `Get-ProxmoxVM`, `Set-ProxmoxVM`, `New-ProxmoxVM` create and clone, `Move-ProxmoxVM` |
| `Drives.Tests.ps1` | Hard disk and DVD drive commands |
| `Snapshot.Tests.ps1` | Snapshot commands |
| `Credential.Tests.ps1` | Saved credentials and their connection settings |
| `Operations.Tests.ps1` | Task history, moving disks, templates, ISO downloads, cloud-init settings, backups |
| `Container.Tests.ps1` | Container commands and templates |
| `Access.Tests.ps1` | Users, API tokens, roles, and permissions |
| `Help.Tests.ps1` | Every command has a synopsis, description, examples, and parameter help |
| `NetworkAdapter.Tests.ps1` | VM NIC commands and NIC string parsing |
| `DiscoveryAndTasks.Tests.ps1` | Node, storage, ISO, and bridge discovery; task polling |

## Integration tests

The integration suite connects to a real Proxmox VE host. By default it runs **read-only** checks: nodes, storage, bridges, the VM list, and VMID allocation. It creates, changes, or deletes a VM only when you opt in to the [write tests](#write-tests-optional).

### 0. Get a Proxmox host (optional)

If you don't have a spare Proxmox VE host, run one nested in Hyper-V. From an elevated PowerShell session on Windows with Hyper-V enabled:

```powershell
.\tools\New-ProxmoxHyperVLab.ps1 -Start
```

This downloads the Proxmox VE 9.3 ISO and checks its checksum. It then creates a generation 2 VM named `pve-lab`, with 4 virtual processors, 4 GB of static memory, and a 64 GB disk, on the Hyper-V `Default Switch`. That switch uses NAT, so the Proxmox host is only reachable from your computer; use `-SwitchName` with an external switch to reach it from elsewhere. It exposes the processor's virtualization extensions, so Proxmox can run its own VMs, and turns on MAC address spoofing, so those VMs can reach the network. It then starts the installer. Install with ext4, then continue below with the address shown on the console. Run `Get-Help .\tools\New-ProxmoxHyperVLab.ps1 -Full` for the other options, such as `-SwitchName`, `-IsoPath`, `-MemoryStartupBytes`, and `-DiskSizeBytes`.

To test the cluster commands (`Get-ProxmoxClusterStatus`, HA, replication, and `Move-ProxmoxVM` between nodes), build a cluster instead. It installs and joins itself:

```powershell
.\tools\New-ProxmoxHyperVLab.ps1 -Cluster
```

This asks for a root password, then creates `pve-lab-01` and `pve-lab-02` (use `-NodeCount 3` for three nodes, which keeps quorum when one is off). Each node has three network adapters:

| Adapter | Hyper-V switch | Proxmox | Addresses |
| --- | --- | --- | --- |
| Management | `pve-lab-mgmt` (internal, with Windows NAT) | `nic0` / `vmbr0` | `10.10.0.11`, `.12`, …; Windows is `10.10.0.1` |
| VM traffic | `Default Switch` | `nic1` / `vmbr1` | DHCP for guests |
| HA sync | `pve-lab-hasync` (private) | `nic2` | `10.10.10.11`, `.12`, … (corosync link 0) |

Management uses its own switch rather than the Default Switch because the Default Switch can change subnet when Windows restarts, which would break the cluster. The installation is unattended. The script uses WSL (Debian or Ubuntu) and Proxmox's `proxmox-auto-install-assistant` to build one ISO per node, with an answer file that sets the host name, addresses, time zone, and a hashed root password. It then waits for each node, creates `vmbr1` and the HA sync address through the API, creates the cluster, and joins the other nodes. Allow 15 to 30 minutes. Two nodes need 8 GB of free memory on the Windows host.
Nested virtualization needs an Intel processor with VT-x, or an AMD processor on Windows 11 or Windows Server 2022 or later. With only 4 GB, keep test VMs small; the integration tests use 512 MB.

### 1. Create an API token in Proxmox

1. Open `https://<proxmox-host>:8006` and sign in as `root` with the **Linux PAM standard authentication** realm.
2. Select **Datacenter**, then **Permissions → API Tokens → Add**.
3. Set **User** to `root@pam` (or a dedicated automation user), and **Token ID** to a name such as `psproxmox`.
4. Choose a permission model:
   - Untick **Privilege Separation** so the token inherits the user's permissions (simplest for a lab).
   - Or leave it ticked and grant the token a role, such as `PVEAuditor` for read-only tests, under **Permissions → Add → API Token Permission** on path `/`. Without a role, a privilege-separated token sees empty storage and bridge lists rather than permission errors.
5. Click **Add** and copy the **Secret** immediately. Proxmox shows it only once.

The full token ID has the form `user@realm!tokenid`, for example `root@pam!psproxmox`.

### 2. Store the token locally with SecretManagement

Never commit tokens or put them in test files. Store the token in a local SecretManagement vault:

```powershell
Install-Module Microsoft.PowerShell.SecretManagement, Microsoft.PowerShell.SecretStore -Scope CurrentUser
Register-SecretVault -Name LocalStore -ModuleName Microsoft.PowerShell.SecretStore -DefaultVault

Import-Module ./PSProxmox.psd1
$secret = Read-Host 'Token secret' -AsSecureString
Save-ProxmoxCredential -Name lab-pve-token -ApiTokenId 'root@pam!psproxmox' -ApiTokenSecret $secret -Server <proxmox-host> -SkipCertificateCheck
```

By default, SecretStore prompts for its vault password. For unattended runs on a trusted lab machine, you can disable the prompt. Secrets remain protected by your OS user profile:

```powershell
Set-SecretStoreConfiguration -Authentication None -Interaction None
```

### 3. Configure and run

The suite reads its target from environment variables. If `PSPROXMOX_TEST_SERVER` or `PSPROXMOX_TEST_CREDENTIAL` is unset, it is skipped.

| Variable | Required | Description |
| --- | --- | --- |
| `PSPROXMOX_TEST_SERVER` | Yes | Host name or IP address, for example `172.18.131.146` |
| `PSPROXMOX_TEST_CREDENTIAL` | Yes | Name of the saved credential, for example `lab-pve-token` |
| `PSPROXMOX_TEST_NODE` | No | Node to test; defaults to the first node returned |
| `PSPROXMOX_TEST_PORT` | No | API port; defaults to `8006` |
| `PSPROXMOX_TEST_VAULT` | No | SecretManagement vault; defaults to the default vault |
| `PSPROXMOX_TEST_SKIP_CERT_CHECK` | No | Set to `false` to enforce TLS validation; the default skips it for self-signed lab certificates |
| `PSPROXMOX_TEST_ALLOW_WRITE` | No | Set to `true` to also run the VM create, change, and remove tests (see below) |
| `PSPROXMOX_TEST_AGENT_VMID` | No | ID of a running VM with the QEMU guest agent; enables the `Invoke-ProxmoxVMGuestCommand` and `Get-ProxmoxVMGuestInfo` tests, which run `hostname` in it |

```powershell
$env:PSPROXMOX_TEST_SERVER = '172.18.131.146'
$env:PSPROXMOX_TEST_CREDENTIAL = 'lab-pve-token'
$env:PSPROXMOX_TEST_NODE = 'pve'

Invoke-Pester -Path ./Tests/Integration -Output Detailed
```

### Write tests (optional)

With `PSPROXMOX_TEST_ALLOW_WRITE=true`, the suite also creates a small VM named `psproxmox-it-<random>` with 512 MB of memory and one NIC on the node's first bridge. It changes the VM with `Set-ProxmoxVM`, including cloud-init settings; adds, grows, moves between storages, and deletes a 1 GB disk; adds and removes a DVD drive; creates, restores, and removes a snapshot; starts, pauses, resumes, and stops the VM; backs it up, restores the backup as a second VM, and deletes both; and converts it to a template. The VMs and backup are deleted at the end, even if a test fails. Tests are skipped when the node lacks what they need: storage that supports snapshots, a second disk storage, or backup storage.

If the node has a container template (see `Get-ProxmoxContainerTemplate`), a container is also created, changed, started, stopped, and deleted. Otherwise that test is skipped.

The token needs more than `PVEAuditor` for this. Grant these roles on `/` with **Permissions → Add → API Token Permission**:

- `PVEVMAdmin`: create, configure, power, snapshot, and delete VMs.
- `PVEDatastoreUser`: create disks on storage and write backups.

The full list of privileges per command area is in [docs/permissions.md](../docs/permissions.md).
- `PVESDNUser`: attach the VM's NIC to a bridge (Proxmox VE 8 and later).

For a lab, `Administrator` on `/` covers both.

```powershell
$env:PSPROXMOX_TEST_ALLOW_WRITE = 'true'
Invoke-Pester -Path ./Tests/Integration -Output Detailed
```

### Cleanup

```powershell
Remove-ProxmoxCredential -Name lab-pve-token
```

Then delete the token in Proxmox under **Datacenter → Permissions → API Tokens**.
