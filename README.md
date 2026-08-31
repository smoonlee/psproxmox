# PSProxmox

PSProxmox is a PowerShell 7 module for managing Proxmox VE from scripts and automation. The module uses PowerShell-native cmdlet names and object flow, with explicit `-Connection` support for multi-server environments and `-Node` for Proxmox node targeting.

This repository is in early preview. The first implementation focuses on connection management, credential storage, API helpers, task handling, VM lifecycle commands, VMID auto-allocation, and VM network adapter configuration.

## Install from source

```powershell
git clone https://github.com/smoonlee/psproxmox.git
Import-Module ./psproxmox/PSProxmox.psd1
```

## Connect

API tokens are recommended for automation:

```powershell
$secret = Read-Host 'Token secret' -AsSecureString
$connection = Connect-ProxmoxServer `
    -Server pve01.example.com `
    -ApiTokenId 'root@pam!automation' `
    -ApiTokenSecret $secret `
    -DefaultNode pve01 `
    -Name lab `
    -SkipCertificateCheck
```

Username/password login is also supported:

```powershell
$credential = Get-Credential
Connect-ProxmoxServer -Server pve01.example.com -Credential $credential -DefaultNode pve01
```

Use `-Connection` to target a specific endpoint when multiple Proxmox servers or clusters are connected:

```powershell
Get-ProxmoxVM -Connection $connection
Get-ProxmoxVM -Connection lab
```

## Saved credentials

Saved credentials use Microsoft.PowerShell.SecretManagement.

```powershell
Save-ProxmoxCredential -Name lab-pve-token -ApiTokenId 'root@pam!automation' -ApiTokenSecret $secret
Get-ProxmoxCredential
Connect-ProxmoxServer -Server pve01.example.com -CredentialName lab-pve-token -DefaultNode pve01
Remove-ProxmoxCredential -Name lab-pve-token
```

## Create a VM

`New-ProxmoxVM` accepts an explicit `-VMId`, but it can also allocate one automatically. It first calls Proxmox's cluster-wide `/cluster/nextid` endpoint, then falls back to `Max(vmid) + 1` from `/cluster/resources` if needed.

```powershell
New-ProxmoxVM `
    -Name docker01 `
    -Node pve01 `
    -ProcessorCount 4 `
    -MemoryGB 8 `
    -Bridge vmbr0 `
    -VlanId 20 `
    -Wait
```

The default NIC is equivalent to:

```text
net0=virtio,bridge=vmbr0
```

With VLAN:

```text
net0=virtio,bridge=vmbr0,tag=20
```

Multiple adapters can be supplied with hashtables:

```powershell
New-ProxmoxVM `
    -Name opnsense01 `
    -Node pve01 `
    -ProcessorCount 2 `
    -MemoryGB 4 `
    -NetworkAdapter @(
        @{ Model = 'VirtIO'; Bridge = 'vmbr0' },
        @{ Model = 'VirtIO'; Bridge = 'vmbr1'; VlanId = 20; Trunks = 10,20,30 }
    )
```

## VM lifecycle

```powershell
Get-ProxmoxVM
Start-ProxmoxVM -VMId 101 -Node pve01 -Wait
Stop-ProxmoxVM -VMId 101 -Node pve01 -Shutdown -Wait
Restart-ProxmoxVM -VMId 101 -Node pve01 -Wait
Remove-ProxmoxVM -VMId 101 -Node pve01 -Wait
```

## VM networking

```powershell
Get-ProxmoxVMNetworkAdapter -VMId 101 -Node pve01

Add-ProxmoxVMNetworkAdapter `
    -VMId 101 `
    -Node pve01 `
    -Index 1 `
    -Bridge vmbr1 `
    -VlanId 30 `
    -Model VirtIO

Set-ProxmoxVMNetworkAdapter -VMId 101 -Node pve01 -Index 1 -Bridge vmbr1 -Trunks 10,20,30
Remove-ProxmoxVMNetworkAdapter -VMId 101 -Node pve01 -Index 1
```

## Tasks

Proxmox mutating API calls often return a UPID. Use `Wait-ProxmoxTask` or `Get-ProxmoxTask` to inspect task status:

```powershell
$upid = Start-ProxmoxVM -VMId 101 -Node pve01
Wait-ProxmoxTask -UPID $upid -Node pve01
```

## Development

```powershell
Install-Module Pester -Scope CurrentUser
Invoke-Pester
```

CI runs Pester on Windows, Ubuntu, and macOS with PowerShell 7.

## Releases

Releases are tracked with `CHANGELOG.md` and GitHub Releases. The release workflow validates that the module manifest version and changelog entry match the release version, runs Pester, packages the module into a zip file, and attaches it to the GitHub release.

PowerShell Gallery publishing is intentionally not part of the first MVP. Once the command surface has settled, a later release can add Gallery publishing for normal `Install-Module` and `Update-Module` update flows.
