<#
.SYNOPSIS
Creates a nested Proxmox VE lab on Hyper-V: a single host, or a cluster that installs and joins itself.

.DESCRIPTION
Creates generation 2 Hyper-V VMs with nested virtualization, so the Proxmox VE installed in them can run its own VMs and containers. Each VM gets 4 virtual processors, 4 GB of static memory, and a 64 GB dynamic disk by default. Every VM has processor virtualization extensions exposed, Dynamic Memory off (Hyper-V doesn't allow it with nested virtualization), Secure Boot with the Microsoft UEFI Certificate Authority template, the disk first in the boot order (an empty disk falls through to the DVD), and automatic checkpoints off.

Without -Cluster, one VM named pve-lab is created with one network adapter on the Default Switch, with MAC address spoofing on so VMs inside Proxmox can reach the network. You install Proxmox VE from the console yourself.

With -Cluster, the nodes pve-lab-01, pve-lab-02 (or -NodeCount of them) are installed and clustered without any clicks. Each node gets three network adapters with fixed MAC addresses:
- nic0, management: on the internal switch pve-lab-mgmt. Windows gets the address <ManagementNetwork>.1 on it and shares its internet connection through NAT, and the nodes get the fixed addresses <ManagementNetwork>.11, .12, and so on. Unlike the Default Switch, this network keeps its addresses when Windows restarts, which a cluster needs.
- nic1, VM traffic: on the Default Switch (or -SwitchName), as the bridge vmbr1, with MAC address spoofing on. Guests attached to vmbr1 get addresses and internet access from the Default Switch.
- nic2, HA sync: on the private switch pve-lab-hasync, with the fixed addresses <HASyncNetwork>.11, .12, and so on. It carries the cluster's corosync traffic (link 0); the management network is the backup link (link 1).

For the unattended installation, the script builds one ISO per node with Proxmox's proxmox-auto-install-assistant, which only runs on Linux, so it needs WSL with a Debian or Ubuntu distribution. It installs the assistant and xorriso there the first time. Each ISO contains an answer file with the node's host name, addresses, time zone, keyboard, and a hashed (not plain text) root password. The script then starts the VMs, waits for Proxmox VE to come up on each node, creates vmbr1 and the nic2 address through the Proxmox API, creates the cluster on the first node, and joins the others.

Without -IsoPath, the Proxmox VE ISO is downloaded from enterprise.proxmox.com and its SHA-256 checksum verified against the published SHA256SUMS.

Run it in an elevated PowerShell 7 session on a Windows host with Hyper-V enabled. Nested virtualization needs an Intel processor with VT-x, or an AMD processor on Windows 11 or Windows Server 2022 or later.

.PARAMETER VMName
Name of the Hyper-V VM, or the name prefix for cluster nodes, which are named <VMName>-01, <VMName>-02, and so on. Cluster node names are also their Proxmox host names. Defaults to pve-lab.

.PARAMETER Cluster
Create, install, and cluster several nodes instead of one VM: pve-lab-01 and pve-lab-02 by default.

.PARAMETER NodeCount
Number of cluster nodes, from 2 to 9. Defaults to 2. Implies -Cluster. Three nodes keep the cluster quorate when one is off.

.PARAMETER ProcessorCount
Number of virtual processors per VM. Defaults to 4.

.PARAMETER MemoryStartupBytes
Static memory per VM. Defaults to 4GB. Proxmox VE needs at least 2 GB, plus whatever its own guests use.

.PARAMETER DiskSizeBytes
Size of each VM's dynamically expanding system disk. Defaults to 64GB.

.PARAMETER SwitchName
Hyper-V virtual switch for the single host's network adapter, or for the cluster nodes' VM traffic adapter (nic1). Defaults to 'Default Switch', which gives VMs internet access through NAT. Because Windows can give the Default Switch a new subnet when it restarts, addresses on it can change.

.PARAMETER ManagementSwitchName
Internal virtual switch for the cluster nodes' management network (nic0). Created if it doesn't exist. Defaults to pve-lab-mgmt.

.PARAMETER ManagementNetwork
First three octets of the /24 management network, such as 10.10.0. Windows gets .1 as the nodes' gateway, and the nodes get .11, .12, and so on. Defaults to 10.10.0.

.PARAMETER HASyncSwitchName
Private virtual switch for the cluster nodes' HA sync (corosync) network (nic2). Created if it doesn't exist. Defaults to pve-lab-hasync.

.PARAMETER HASyncNetwork
First three octets of the /24 HA sync network. The nodes get .11, .12, and so on. Defaults to 10.10.10.

.PARAMETER DnsServer
DNS server for the cluster nodes. Defaults to 1.1.1.1.

.PARAMETER Domain
DNS domain of the cluster nodes, which are named <node>.<Domain>. Defaults to lab.local.

.PARAMETER ClusterName
Name of the Proxmox VE cluster. Defaults to the value of -VMName.

.PARAMETER RootPassword
Root password for the cluster nodes, at least 8 characters. You're asked for it if it isn't given.

.PARAMETER Keyboard
Keyboard layout for the cluster nodes, such as en-gb or de. Defaults to the layout matching your Windows region, or en-us.

.PARAMETER TimeZone
Time zone for the cluster nodes, in tz database form such as Europe/London. Defaults to the Windows time zone.

.PARAMETER WslDistribution
WSL distribution used to build the unattended ISOs. It must be Debian or Ubuntu based. Defaults to your default WSL distribution.

.PARAMETER InstallTimeoutMinutes
How long to wait for each cluster node to finish installing and start its API. Defaults to 45.

.PARAMETER SkipClusterSetup
Install the cluster nodes but don't configure their extra networks or create the cluster.

.PARAMETER Path
Folder for the VMs' configuration and disks. Defaults to the Hyper-V host's default locations.

.PARAMETER IsoPath
Path of a Proxmox VE ISO to use instead of downloading one.

.PARAMETER ProxmoxVersion
Proxmox VE ISO version to download when -IsoPath isn't given, as in proxmox-ve_<version>.iso. Defaults to 9.3-1.

.PARAMETER DownloadFolder
Folder to download the ISO to. The unattended cluster ISOs are written to a subfolder named after -VMName. Defaults to your Downloads folder. An existing ISO with a matching checksum is reused.

.PARAMETER Start
Single host only: start the VM and open its console with Virtual Machine Connection. Cluster nodes always start.

.EXAMPLE
.\tools\New-ProxmoxHyperVLab.ps1 -Start

Downloads Proxmox VE 9.3, creates the pve-lab VM with 4 processors and 4 GB of memory on the Default Switch, and starts the installer.

.EXAMPLE
.\tools\New-ProxmoxHyperVLab.ps1 -Cluster

Builds unattended ISOs, then creates, installs, and clusters pve-lab-01 (10.10.0.11) and pve-lab-02 (10.10.0.12). Asks for the root password first.

.EXAMPLE
$password = Read-Host -AsSecureString 'Root password'
.\tools\New-ProxmoxHyperVLab.ps1 -NodeCount 3 -MemoryStartupBytes 3GB -RootPassword $password -TimeZone Europe/London

Creates a three-node cluster, pve-lab-01 to pve-lab-03, with 3 GB of memory each.

.EXAMPLE
.\tools\New-ProxmoxHyperVLab.ps1 -VMName pve02 -IsoPath D:\ISO\proxmox-ve_9.3-1.iso -DiskSizeBytes 128GB

Creates a single host named pve02 with a 128 GB disk from an ISO you already have.
#>

#Requires -Version 7.2
#Requires -RunAsAdministrator
#Requires -Modules Hyper-V

[CmdletBinding(SupportsShouldProcess)]
param(
    [ValidatePattern('^[a-zA-Z][a-zA-Z0-9-]{0,59}$')]
    [string] $VMName = 'pve-lab',

    [switch] $Cluster,

    [ValidateRange(2, 9)]
    [int] $NodeCount = 2,

    [ValidateRange(1, 240)]
    [int] $ProcessorCount = 4,

    [ValidateRange(2GB, 1TB)]
    [long] $MemoryStartupBytes = 4GB,

    [ValidateRange(32GB, 64TB)]
    [long] $DiskSizeBytes = 64GB,

    [ValidateNotNullOrEmpty()]
    [string] $SwitchName = 'Default Switch',

    [ValidateNotNullOrEmpty()]
    [string] $ManagementSwitchName = 'pve-lab-mgmt',

    [ValidatePattern('^(25[0-5]|2[0-4]\d|1?\d?\d)(\.(25[0-5]|2[0-4]\d|1?\d?\d)){2}$')]
    [string] $ManagementNetwork = '10.10.0',

    [ValidateNotNullOrEmpty()]
    [string] $HASyncSwitchName = 'pve-lab-hasync',

    [ValidatePattern('^(25[0-5]|2[0-4]\d|1?\d?\d)(\.(25[0-5]|2[0-4]\d|1?\d?\d)){2}$')]
    [string] $HASyncNetwork = '10.10.10',

    [ValidateScript({ [System.Net.IPAddress]::TryParse($_, [ref] $null) })]
    [string] $DnsServer = '1.1.1.1',

    [ValidatePattern('^[a-zA-Z0-9-]+(\.[a-zA-Z0-9-]+)+$')]
    [string] $Domain = 'lab.local',

    [ValidatePattern('^[a-zA-Z0-9-]{1,15}$')]
    [string] $ClusterName,

    [securestring] $RootPassword,

    [ValidateSet('de', 'de-ch', 'dk', 'en-gb', 'en-us', 'es', 'fi', 'fr', 'fr-be', 'fr-ca', 'fr-ch', 'hu', 'is', 'it', 'jp', 'lt', 'mk', 'nl', 'no', 'pl', 'pt', 'pt-br', 'se', 'si', 'tr')]
    [string] $Keyboard,

    [string] $TimeZone,

    [string] $WslDistribution,

    [ValidateRange(5, 240)]
    [int] $InstallTimeoutMinutes = 45,

    [switch] $SkipClusterSetup,

    [string] $Path,

    [ValidateScript({ Test-Path -LiteralPath $_ -PathType Leaf })]
    [string] $IsoPath,

    [ValidatePattern('^\d+\.\d+-\d+$')]
    [string] $ProxmoxVersion = '9.3-1',

    [string] $DownloadFolder = (Join-Path ([Environment]::GetFolderPath('UserProfile')) 'Downloads'),

    [switch] $Start
)

$ErrorActionPreference = 'Stop'

#region Helpers

function Get-ProxmoxIso {
    [CmdletBinding(SupportsShouldProcess)]
    param()

    if ($IsoPath) { return (Resolve-Path -LiteralPath $IsoPath).Path }

    $isoName = "proxmox-ve_$ProxmoxVersion.iso"
    $baseUrl = 'https://enterprise.proxmox.com/iso'
    $target = Join-Path $DownloadFolder $isoName

    $sums = (Invoke-WebRequest -Uri "$baseUrl/SHA256SUMS" -UseBasicParsing).Content
    if ($sums -is [byte[]]) { $sums = [Text.Encoding]::ASCII.GetString($sums) }
    $sumLine = $sums -split "`n" | Where-Object { $_ -match "^\s*[0-9a-f]{64}\s+\*?$([regex]::Escape($isoName))\s*$" } | Select-Object -First 1
    if (-not $sumLine) { throw "$isoName isn't listed at $baseUrl. Check -ProxmoxVersion." }
    $expectedHash = ($sumLine.Trim() -split '\s+')[0].ToUpperInvariant()

    if ((Test-Path -LiteralPath $target) -and (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash -eq $expectedHash) {
        Write-Verbose "Reusing $target; its checksum matches."
        return $target
    }
    if (-not $PSCmdlet.ShouldProcess($target, "Download $baseUrl/$isoName")) { return $target }

    New-Item -ItemType Directory -Path $DownloadFolder -Force | Out-Null
    Write-Information "Downloading $isoName to $DownloadFolder..." -InformationAction Continue
    if (Get-Command Start-BitsTransfer -ErrorAction SilentlyContinue) {
        Start-BitsTransfer -Source "$baseUrl/$isoName" -Destination $target -DisplayName $isoName
    }
    else {
        $progress = $ProgressPreference
        $ProgressPreference = 'SilentlyContinue'
        try { Invoke-WebRequest -Uri "$baseUrl/$isoName" -OutFile $target -UseBasicParsing }
        finally { $ProgressPreference = $progress }
    }
    $actualHash = (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash
    if ($actualHash -ne $expectedHash) {
        Remove-Item -LiteralPath $target -Force
        throw "The downloaded $isoName has SHA-256 $actualHash, but SHA256SUMS lists $expectedHash. The file was deleted; try again."
    }
    $target
}

function Add-LabVM {
    param(
        [string] $Name,
        [string] $VhdPath,
        [string] $Iso,
        # Each adapter: @{ Name; Switch; Mac (optional, 12 hex digits); Spoofing (bool) }
        [hashtable[]] $Adapters,
        [string] $Notes
    )

    $newVM = @{
        Name = $Name
        Generation = 2
        MemoryStartupBytes = $MemoryStartupBytes
        NewVHDPath = $VhdPath
        NewVHDSizeBytes = $DiskSizeBytes
        SwitchName = $Adapters[0].Switch
    }
    if ($Path) { $newVM.Path = $Path }
    $vm = New-VM @newVM
    $script:createdVMs.Add([pscustomobject]@{ VM = $vm; VhdPath = $VhdPath })

    Set-VMMemory -VM $vm -DynamicMemoryEnabled $false -StartupBytes $MemoryStartupBytes
    Set-VMProcessor -VM $vm -Count $ProcessorCount -ExposeVirtualizationExtensions $true
    Get-VMNetworkAdapter -VM $vm | Rename-VMNetworkAdapter -NewName $Adapters[0].Name
    for ($index = 1; $index -lt $Adapters.Count; $index++) {
        Add-VMNetworkAdapter -VM $vm -Name $Adapters[$index].Name -SwitchName $Adapters[$index].Switch
    }
    foreach ($adapter in $Adapters) {
        $settings = @{ MacAddressSpoofing = if ($adapter.Spoofing) { 'On' } else { 'Off' } }
        if ($adapter.Mac) { $settings.StaticMacAddress = $adapter.Mac }
        Get-VMNetworkAdapter -VM $vm -Name $adapter.Name | Set-VMNetworkAdapter @settings
    }
    Set-VM -VM $vm -AutomaticCheckpointsEnabled $false -AutomaticStopAction ShutDown -AutomaticStartAction Nothing -Notes "$Notes Created by PSProxmox tools/New-ProxmoxHyperVLab.ps1."

    $dvd = Add-VMDvdDrive -VM $vm -Path $Iso -Passthru
    $disk = Get-VMHardDiskDrive -VM $vm | Select-Object -First 1
    Set-VMFirmware -VM $vm -EnableSecureBoot On -SecureBootTemplate MicrosoftUEFICertificateAuthority -BootOrder $disk, $dvd
    $vm
}

function Invoke-Wsl {
    # Runs a bash script as root in WSL. Arguments to wsl.exe go through a shell, so the script travels as a file and
    # secrets through standard input.
    param([string] $Script, [string] $InputText)

    $file = Join-Path ([IO.Path]::GetTempPath()) "pve-lab-$([guid]::NewGuid().ToString('n')).sh"
    [IO.File]::WriteAllText($file, "set -euo pipefail`n" + ($Script -replace "`r", ''))
    try {
        $output = if ($PSBoundParameters.ContainsKey('InputText')) {
            $InputText | & wsl.exe @script:wslArgs -u root -- bash (ConvertTo-WslPath $file) 2>&1
        }
        else {
            & wsl.exe @script:wslArgs -u root -- bash (ConvertTo-WslPath $file) 2>&1
        }
        if ($LASTEXITCODE) { throw "The command in WSL failed with exit code ${LASTEXITCODE}:`n$($output -join "`n")" }
        $output | ForEach-Object { "$_" }
    }
    finally { Remove-Item -LiteralPath $file -ErrorAction SilentlyContinue }
}

function ConvertTo-WslPath([string] $WindowsPath) {
    $converted = & wsl.exe @script:wslArgs -- wslpath -a ($WindowsPath -replace '\\', '/')
    if ($LASTEXITCODE -or -not $converted) { throw "WSL couldn't convert the path $WindowsPath." }
    "$converted".Trim()
}

function ConvertTo-BashString([string] $Value) { "'" + ($Value -replace "'", "'\''") + "'" }

function ConvertTo-TomlString([string] $Value) { '"' + ($Value -replace '\\', '\\' -replace '"', '\"') + '"' }

function Connect-LabNode([string] $Address, [securestring] $Password) {
    $deadline = (Get-Date).AddMinutes(5)
    while ($true) {
        try {
            $login = Invoke-RestMethod -Method Post -Uri "https://${Address}:8006/api2/json/access/ticket" -Body @{ username = 'root@pam'; password = [System.Net.NetworkCredential]::new('', $Password).Password } -SkipCertificateCheck -TimeoutSec 30
            return [pscustomobject]@{
                Address = $Address
                Headers = @{ Cookie = "PVEAuthCookie=$($login.data.ticket)"; CSRFPreventionToken = $login.data.CSRFPreventionToken }
            }
        }
        catch {
            if ((Get-Date) -gt $deadline) { throw "Couldn't sign in to $Address as root@pam: $($_.Exception.Message)" }
            Start-Sleep -Seconds 10
        }
    }
}

function Invoke-LabApi {
    param($Session, [string] $Method = 'Get', [string] $ApiPath, [hashtable] $Body)
    $request = @{ Method = $Method; Uri = "https://$($Session.Address):8006/api2/json$ApiPath"; Headers = $Session.Headers; SkipCertificateCheck = $true; TimeoutSec = 60 }
    if ($Body) { $request.Body = $Body }
    (Invoke-RestMethod @request).data
}

function Wait-LabTask($Session, [string] $Node, [string] $Upid, [int] $TimeoutSeconds = 600) {
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    do {
        Start-Sleep -Seconds 2
        $status = Invoke-LabApi -Session $Session -ApiPath "/nodes/$Node/tasks/$([uri]::EscapeDataString($Upid))/status"
        if ($status.status -eq 'stopped') {
            if ($status.exitstatus -ne 'OK' -and $status.exitstatus -notlike 'WARNINGS*') { throw "Task $Upid on $Node failed: $($status.exitstatus)" }
            return
        }
    } while ((Get-Date) -lt $deadline)
    throw "Task $Upid on $Node didn't finish within $TimeoutSeconds seconds."
}

function Wait-LabApi([string] $Name, [string] $Address, [datetime] $Deadline) {
    while ((Get-Date) -lt $Deadline) {
        try {
            $response = Invoke-WebRequest -Uri "https://${Address}:8006/api2/json/version" -SkipCertificateCheck -SkipHttpErrorCheck -TimeoutSec 5
            if ($response.StatusCode -in 200, 401) { return }
        }
        catch { Write-Verbose "$Name isn't answering yet: $($_.Exception.Message)" }
        Start-Sleep -Seconds 15
    }
    throw "$Name ($Address) didn't start its Proxmox API within $InstallTimeoutMinutes minutes. Check its console: vmconnect localhost $Name"
}

#endregion

if ($PSBoundParameters.ContainsKey('NodeCount')) { $Cluster = [switch] $true }
if (-not $ClusterName) { $ClusterName = $VMName }
$vmNames = if ($Cluster) { 1..$NodeCount | ForEach-Object { '{0}-{1:00}' -f $VMName, $_ } } else { @($VMName) }

# Check everything before changing anything, so a clash doesn't leave half a lab behind.
$vhdRoot = if ($Path) { $null } else { (Get-VMHost).VirtualHardDiskPath }
$plan = foreach ($name in $vmNames) {
    if (Get-VM -Name $name -ErrorAction SilentlyContinue) {
        throw "A Hyper-V VM named '$name' already exists. Choose another -VMName, or remove it first."
    }
    $vhdFolder = if ($Path) { Join-Path $Path "$name\Virtual Hard Disks" } else { Join-Path $vhdRoot $name }
    $vhdPath = Join-Path $vhdFolder "$name.vhdx"
    if (Test-Path -LiteralPath $vhdPath) { throw "$vhdPath already exists. Remove it, or choose another -VMName or -Path." }
    [pscustomobject]@{ Name = $name; VhdPath = $vhdPath }
}

if (-not (Get-VMSwitch -Name $SwitchName -ErrorAction SilentlyContinue)) {
    throw "Virtual switch '$SwitchName' doesn't exist. Get-VMSwitch lists the available switches."
}

$requiredBytes = $MemoryStartupBytes * $vmNames.Count
$freeBytes = [long] (Get-CimInstance -ClassName Win32_OperatingSystem).FreePhysicalMemory * 1KB
if ($requiredBytes -gt $freeBytes) {
    Write-Warning ('The VMs need {0:N1} GB of memory but only {1:N1} GB is free; they may not all start. Lower -MemoryStartupBytes or -NodeCount, or close other VMs.' -f ($requiredBytes / 1GB), ($freeBytes / 1GB))
}

$script:createdVMs = [System.Collections.Generic.List[object]]::new()

#region Single host

if (-not $Cluster) {
    $iso = Get-ProxmoxIso
    if (-not $PSCmdlet.ShouldProcess($VMName, "Create Proxmox VE lab VM ($ProcessorCount vCPU, $($MemoryStartupBytes / 1GB) GB memory, $($DiskSizeBytes / 1GB) GB disk, switch '$SwitchName')")) {
        return
    }
    try {
        $vm = Add-LabVM -Name $VMName -VhdPath $plan[0].VhdPath -Iso $iso -Notes 'Proxmox VE lab host (nested virtualization).' -Adapters @(
            @{ Name = 'Network Adapter'; Switch = $SwitchName; Spoofing = $true }
        )
    }
    catch {
        Write-Warning "Creating $VMName failed; removing the half-created VM and its disk."
        foreach ($item in $script:createdVMs) {
            Remove-VM -VM $item.VM -Force -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $item.VhdPath -Force -ErrorAction SilentlyContinue
        }
        throw
    }
    if ($Start) {
        Start-VM -VM $vm
        Start-Process vmconnect.exe -ArgumentList 'localhost', "`"$VMName`""
    }

    Get-VM -Name $VMName | Select-Object Name, State, ProcessorCount,
        @{ Name = 'MemoryGB'; Expression = { $_.MemoryStartup / 1GB } },
        @{ Name = 'NestedVirtualization'; Expression = { (Get-VMProcessor -VM $_).ExposeVirtualizationExtensions } },
        @{ Name = 'Switch'; Expression = { $SwitchName } },
        @{ Name = 'Iso'; Expression = { $iso } }

    $install = if ($Start) { 'Install' } else { "Run Start-VM $VMName and vmconnect localhost $VMName, then install" }
    Write-Information -InformationAction Continue @"

Next steps:
  1. $install Proxmox VE. Choose ext4 for the disk; ZFS wants more than $($MemoryStartupBytes / 1GB) GB of memory.
  2. Browse to https://<address shown on the console>:8006 and sign in as root.
  3. Create an API token (see Tests/TESTING.md), then save and use it:
       Save-ProxmoxCredential -Name lab -Server <address> -SkipCertificateCheck
       Connect-ProxmoxServer -CredentialName lab
"@
    return
}

#endregion

#region Cluster: checks and answer files

if ($SwitchName -in $ManagementSwitchName, $HASyncSwitchName -or $ManagementSwitchName -eq $HASyncSwitchName) {
    throw '-SwitchName, -ManagementSwitchName, and -HASyncSwitchName must be three different switches.'
}
if ($ManagementNetwork -eq $HASyncNetwork) { throw '-ManagementNetwork and -HASyncNetwork must be different networks.' }

$managementSwitch = Get-VMSwitch -Name $ManagementSwitchName -ErrorAction SilentlyContinue
if ($managementSwitch -and $managementSwitch.SwitchType -ne 'Internal') {
    throw "Switch '$ManagementSwitchName' is $($managementSwitch.SwitchType); the management network needs an Internal switch so Windows can reach the nodes. Choose another -ManagementSwitchName."
}
$hostAlias = "vEthernet ($ManagementSwitchName)"
$gateway = "$ManagementNetwork.1"
$clash = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
    Where-Object { $_.IPAddress -like "$ManagementNetwork.*" -and $_.InterfaceAlias -ne $hostAlias }
if ($clash) { throw "Windows already uses $($clash[0].IPAddress) on '$($clash[0].InterfaceAlias)'. Choose another -ManagementNetwork." }

if (-not $RootPassword -and -not $WhatIfPreference) {
    $RootPassword = Read-Host -AsSecureString 'Root password for the Proxmox VE nodes (at least 8 characters)'
}
$plainPassword = if ($RootPassword) { [System.Net.NetworkCredential]::new('', $RootPassword).Password } else { 'whatif-placeholder' }
if ($plainPassword.Length -lt 8) { throw 'The root password must be at least 8 characters.' }

$region = [System.Globalization.RegionInfo]::CurrentRegion.TwoLetterISORegionName.ToLowerInvariant()
if (-not $Keyboard) {
    $layouts = (Get-Variable Keyboard).Attributes.Where({ $_ -is [ValidateSet] }).ValidValues
    $Keyboard = if ($region -eq 'gb') { 'en-gb' } elseif ($region -in $layouts) { $region } else { 'en-us' }
}
if (-not $TimeZone) {
    $iana = $null
    $TimeZone = if ([TimeZoneInfo]::TryConvertWindowsIdToIanaId((Get-TimeZone).Id, [ref] $iana)) { $iana } else { 'UTC' }
}

$script:wslArgs = if ($WslDistribution) { @('-d', $WslDistribution) } else { @() }
$null = & wsl.exe @script:wslArgs -- true 2>&1
if ($LASTEXITCODE) { throw 'WSL is needed to build the unattended ISOs, but no WSL distribution could be started. Install one with: wsl --install -d Ubuntu' }

# Hyper-V's 00-15-5D prefix, then a byte derived from the lab name so two labs don't clash, the node, and the NIC.
$labByte = [int] (([Text.Encoding]::UTF8.GetBytes($VMName) | Measure-Object -Sum).Sum % 256)
$nodes = for ($index = 0; $index -lt $plan.Count; $index++) {
    $macs = 1..3 | ForEach-Object { '00155D{0:X2}{1:X2}{2:X2}' -f $labByte, ($index + 1), $_ }
    [pscustomobject]@{
        Name = $plan[$index].Name
        VhdPath = $plan[$index].VhdPath
        Fqdn = "$($plan[$index].Name).$Domain"
        ManagementAddress = "$ManagementNetwork.$(11 + $index)"
        HASyncAddress = "$HASyncNetwork.$(11 + $index)"
        Macs = $macs
        Iso = $null
    }
}

$iso = Get-ProxmoxIso
$isoFolder = Join-Path $DownloadFolder $VMName
$summary = "$($vmNames -join ', ') ($ProcessorCount vCPU, $($MemoryStartupBytes / 1GB) GB memory, $($DiskSizeBytes / 1GB) GB disk each; management $ManagementNetwork.0/24 on '$ManagementSwitchName', VM traffic on '$SwitchName', HA sync $HASyncNetwork.0/24 on '$HASyncSwitchName')"
if (-not $PSCmdlet.ShouldProcess($summary, 'Build unattended ISOs, create, install, and cluster Proxmox VE lab nodes')) {
    return
}

Write-Information 'Preparing proxmox-auto-install-assistant in WSL...' -InformationAction Continue
Invoke-Wsl @'
command -v apt-get >/dev/null || { echo 'This WSL distribution has no apt-get; use a Debian or Ubuntu distribution (-WslDistribution).' >&2; exit 1; }
if ! command -v proxmox-auto-install-assistant >/dev/null || ! command -v xorriso >/dev/null; then
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -qq
    apt-get install -y -qq curl xorriso openssl >/dev/null
    base=http://download.proxmox.com/debian/pve
    file=$(curl -fsSL "$base/dists/trixie/pve-no-subscription/binary-amd64/Packages.gz" | gunzip |
        awk '/^Package: proxmox-auto-install-assistant$/ { found = 1 } found && /^Filename:/ { print $2; found = 0 }' | sort -V | tail -n 1)
    curl -fsSL -o /tmp/proxmox-auto-install-assistant.deb "$base/$file"
    apt-get install -y -qq /tmp/proxmox-auto-install-assistant.deb >/dev/null
fi
proxmox-auto-install-assistant --version
'@ | Write-Verbose

$passwordHash = (Invoke-Wsl -Script "tr -d '\r\n' | openssl passwd -6 -stdin" -InputText $plainPassword | Select-Object -Last 1).Trim()
if ($passwordHash -notmatch '^\$6\$') { throw "Hashing the root password failed: $passwordHash" }

New-Item -ItemType Directory -Path $isoFolder -Force | Out-Null
$wslSourceIso = ConvertTo-WslPath $iso
foreach ($node in $nodes) {
    $macPairs = $node.Macs | ForEach-Object { ($_ -replace '(..)(?!$)', '$1:').ToLowerInvariant() }
    $answer = @"
[global]
keyboard = $(ConvertTo-TomlString $Keyboard)
country = $(ConvertTo-TomlString $region)
fqdn = $(ConvertTo-TomlString $node.Fqdn)
mailto = $(ConvertTo-TomlString "root@$Domain")
timezone = $(ConvertTo-TomlString $TimeZone)
root-password-hashed = $(ConvertTo-TomlString $passwordHash)

[network]
source = "from-answer"
cidr = "$($node.ManagementAddress)/24"
gateway = "$gateway"
dns = "$DnsServer"
filter.ID_NET_NAME_MAC = "*$($node.Macs[0].ToLowerInvariant())"

[network.interface-name-pinning]
enabled = true

[network.interface-name-pinning.mapping]
"$($macPairs[0])" = "nic0"
"$($macPairs[1])" = "nic1"
"$($macPairs[2])" = "nic2"

[disk-setup]
filesystem = "ext4"
disk-list = ["sda"]
"@
    $answerPath = Join-Path $isoFolder "$($node.Name).answer.toml"
    $node.Iso = Join-Path $isoFolder "$($node.Name).iso"
    [IO.File]::WriteAllText($answerPath, ($answer -replace "`r", ''))
    Remove-Item -LiteralPath $node.Iso -ErrorAction SilentlyContinue

    Write-Information "Building the unattended ISO for $($node.Name)..." -InformationAction Continue
    $wslAnswer = ConvertTo-BashString (ConvertTo-WslPath $answerPath)
    Invoke-Wsl @"
proxmox-auto-install-assistant validate-answer $wslAnswer
staging=`$(mktemp -d)
trap 'rm -rf "`$staging"' EXIT
proxmox-auto-install-assistant prepare-iso $(ConvertTo-BashString $wslSourceIso) --fetch-from iso --answer-file $wslAnswer --output $(ConvertTo-BashString (ConvertTo-WslPath $node.Iso)) --tmp "`$staging"
"@ | Write-Verbose
    if (-not (Test-Path -LiteralPath $node.Iso)) { throw "proxmox-auto-install-assistant didn't create $($node.Iso)." }
}

#endregion

#region Cluster: Hyper-V

$createdSwitches = [System.Collections.Generic.List[object]]::new()
$createdNat = $null
try {
    if (-not $managementSwitch) {
        $managementSwitch = New-VMSwitch -Name $ManagementSwitchName -SwitchType Internal -Notes 'Proxmox VE lab management network. Created by PSProxmox tools/New-ProxmoxHyperVLab.ps1.'
        $createdSwitches.Add($managementSwitch)
    }
    if (-not (Get-NetIPAddress -InterfaceAlias $hostAlias -IPAddress $gateway -ErrorAction SilentlyContinue)) {
        New-NetIPAddress -InterfaceAlias $hostAlias -IPAddress $gateway -PrefixLength 24 | Out-Null
    }
    if (-not (Get-NetNat -ErrorAction SilentlyContinue | Where-Object InternalIPInterfaceAddressPrefix -EQ "$ManagementNetwork.0/24")) {
        try { $createdNat = New-NetNat -Name $ManagementSwitchName -InternalIPInterfaceAddressPrefix "$ManagementNetwork.0/24" }
        catch { Write-Warning "Couldn't create a NAT for $ManagementNetwork.0/24, so the nodes won't reach the internet through the management network (the cluster still works): $($_.Exception.Message)" }
    }
    if (-not (Get-VMSwitch -Name $HASyncSwitchName -ErrorAction SilentlyContinue)) {
        $createdSwitches.Add((New-VMSwitch -Name $HASyncSwitchName -SwitchType Private -Notes 'Proxmox VE lab HA sync (corosync) network. Created by PSProxmox tools/New-ProxmoxHyperVLab.ps1.'))
    }

    foreach ($node in $nodes) {
        $null = Add-LabVM -Name $node.Name -VhdPath $node.VhdPath -Iso $node.Iso -Notes "Proxmox VE lab cluster node $($node.Name) (nested virtualization), $($node.ManagementAddress)." -Adapters @(
            @{ Name = 'Management'; Switch = $ManagementSwitchName; Mac = $node.Macs[0]; Spoofing = $false }
            @{ Name = 'VM traffic'; Switch = $SwitchName; Mac = $node.Macs[1]; Spoofing = $true }
            @{ Name = 'HA sync'; Switch = $HASyncSwitchName; Mac = $node.Macs[2]; Spoofing = $false }
        )
    }
}
catch {
    Write-Warning 'Creating the lab failed; removing what this run created.'
    foreach ($item in $script:createdVMs) {
        Remove-VM -VM $item.VM -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $item.VhdPath -Force -ErrorAction SilentlyContinue
    }
    if ($createdNat) { $createdNat | Remove-NetNat -Confirm:$false -ErrorAction SilentlyContinue }
    foreach ($switch in $createdSwitches) { Remove-VMSwitch -VMSwitch $switch -Force -ErrorAction SilentlyContinue }
    throw
}

foreach ($node in $nodes) { Start-VM -Name $node.Name }
Write-Information "Started $($vmNames -join ', '). Proxmox VE installs itself on each; watch with: vmconnect localhost $($nodes[0].Name)" -InformationAction Continue

#endregion

#region Cluster: networks and cluster

if (-not $SkipClusterSetup) {
    $deadline = (Get-Date).AddMinutes($InstallTimeoutMinutes)
    $sessions = @{}
    foreach ($node in $nodes) {
        Write-Information "Waiting for $($node.Name) ($($node.ManagementAddress)) to finish installing..." -InformationAction Continue
        Wait-LabApi -Name $node.Name -Address $node.ManagementAddress -Deadline $deadline
        $session = Connect-LabNode -Address $node.ManagementAddress -Password $RootPassword
        $sessions[$node.Name] = $session

        $interfaces = @(Invoke-LabApi -Session $session -ApiPath "/nodes/$($node.Name)/network")
        foreach ($required in 'nic1', 'nic2') {
            if ($required -notin $interfaces.iface) { throw "$($node.Name) has no $required network interface; found $($interfaces.iface -join ', ')." }
        }
        if ('vmbr1' -notin $interfaces.iface) {
            Invoke-LabApi -Session $session -Method Post -ApiPath "/nodes/$($node.Name)/network" -Body @{
                iface = 'vmbr1'; type = 'bridge'; bridge_ports = 'nic1'; autostart = 1; comments = "VM traffic (Hyper-V switch $SwitchName)"
            } | Out-Null
        }
        Invoke-LabApi -Session $session -Method Put -ApiPath "/nodes/$($node.Name)/network/nic2" -Body @{
            type = 'eth'; cidr = "$($node.HASyncAddress)/24"; autostart = 1; comments = 'HA sync (corosync link 0)'
        } | Out-Null
        $upid = Invoke-LabApi -Session $session -Method Put -ApiPath "/nodes/$($node.Name)/network"
        if ($upid) { Wait-LabTask -Session $session -Node $node.Name -Upid $upid }
        Write-Information "$($node.Name): vmbr1 on nic1 for VM traffic, $($node.HASyncAddress) on nic2 for HA sync." -InformationAction Continue
    }

    $first = $nodes[0]
    $firstSession = $sessions[$first.Name]
    if (-not (@(Invoke-LabApi -Session $firstSession -ApiPath '/cluster/status') | Where-Object type -EQ 'cluster')) {
        Write-Information "Creating cluster $ClusterName on $($first.Name)..." -InformationAction Continue
        $upid = Invoke-LabApi -Session $firstSession -Method Post -ApiPath '/cluster/config' -Body @{
            clustername = $ClusterName; link0 = $first.HASyncAddress; link1 = $first.ManagementAddress
        }
        Wait-LabTask -Session $firstSession -Node $first.Name -Upid $upid
    }

    $joinInfo = Invoke-LabApi -Session $firstSession -ApiPath '/cluster/config/join'
    $fingerprint = ($joinInfo.nodelist | Where-Object name -EQ $joinInfo.preferred_node | Select-Object -First 1).pve_fp
    if (-not $fingerprint) { throw "Couldn't read $($first.Name)'s certificate fingerprint for joining the cluster." }

    foreach ($node in $nodes | Select-Object -Skip 1) {
        $members = @(Invoke-LabApi -Session $firstSession -ApiPath '/cluster/status') | Where-Object type -EQ 'node'
        if ($node.Name -in $members.name) { continue }

        Write-Information "Joining $($node.Name) to $ClusterName..." -InformationAction Continue
        # Joining replaces the node's authentication key, so the join task is followed from the first node instead.
        Invoke-LabApi -Session $sessions[$node.Name] -Method Post -ApiPath '/cluster/config/join' -Body @{
            hostname = $first.ManagementAddress; fingerprint = $fingerprint; password = $plainPassword
            link0 = $node.HASyncAddress; link1 = $node.ManagementAddress
        } | Out-Null

        $joinDeadline = (Get-Date).AddMinutes(10)
        do {
            Start-Sleep -Seconds 10
            $member = @(Invoke-LabApi -Session $firstSession -ApiPath '/cluster/status') | Where-Object { $_.type -eq 'node' -and $_.name -eq $node.Name }
        } while (-not ($member -and $member.online -eq 1) -and (Get-Date) -lt $joinDeadline)
        if (-not ($member -and $member.online -eq 1)) { throw "$($node.Name) didn't come online in cluster $ClusterName within 10 minutes. Check 'pvecm status' on $($first.Name)." }
    }

    $status = @(Invoke-LabApi -Session $firstSession -ApiPath '/cluster/status')
    $quorate = ($status | Where-Object type -EQ 'cluster').quorate -eq 1
    $status | Where-Object type -EQ 'node' | Sort-Object name | Select-Object @{ Name = 'Node'; Expression = { $_.name } },
        @{ Name = 'Online'; Expression = { $_.online -eq 1 } },
        @{ Name = 'Management'; Expression = { $name = $_.name; ($nodes | Where-Object Name -EQ $name).ManagementAddress } },
        @{ Name = 'HASync'; Expression = { $name = $_.name; ($nodes | Where-Object Name -EQ $name).HASyncAddress } },
        @{ Name = 'Cluster'; Expression = { $ClusterName } },
        @{ Name = 'Quorate'; Expression = { $quorate } }
}

$quorumNote = if ($nodes.Count -eq 2) {
    "`n  With two nodes, the cluster loses quorum when either is off. For lab use, run 'pvecm expected 1' on the remaining node, or use -NodeCount 3."
}
$setupNote = if ($SkipClusterSetup) {
    "  The nodes are installing. Configure vmbr1, the nic2 addresses, and the cluster yourself, or rerun without -SkipClusterSetup on new VMs.`n"
}
Write-Information -InformationAction Continue @"

$setupNote  Web UI:   https://$($nodes[0].ManagementAddress):8006 (root, the password you gave)
  Connect:  Connect-ProxmoxServer -Server $($nodes[0].ManagementAddress) -Credential root@pam -DefaultNode $($nodes[0].Name) -SkipCertificateCheck
            Get-ProxmoxClusterStatus; Get-ProxmoxNode
  Guests:   attach VM network adapters to vmbr1 (VM traffic) to get DHCP and internet from '$SwitchName'.
  ISOs:     $isoFolder (delete them once the nodes are installed).$quorumNote
"@

#endregion
