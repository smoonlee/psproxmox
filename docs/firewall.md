# Firewall

PSProxmox manages the Proxmox VE firewall: rules, options, IP sets, and security groups. Hyper-V has no per-VM firewall of its own; the closest Windows equivalents are the `NetSecurity` commands (`Get-NetFirewallRule`, `Set-NetFirewallProfile`). Proxmox filters traffic on the host, for the host itself and for every VM and container network adapter that has the firewall flag set.

- [Firewall levels](#firewall-levels)
- [Turning the firewall on](#turning-the-firewall-on)
- [Rules](#rules): `Get-ProxmoxFirewallRule`, `New-ProxmoxFirewallRule`, `Set-ProxmoxFirewallRule`, `Remove-ProxmoxFirewallRule`
- [Options](#options): `Get-ProxmoxFirewallOption`, `Set-ProxmoxFirewallOption`
- [IP sets](#ip-sets): `Get-ProxmoxFirewallIPSet`, `New-ProxmoxFirewallIPSet`, `Remove-ProxmoxFirewallIPSet`, `Add-ProxmoxFirewallIPSetEntry`, `Remove-ProxmoxFirewallIPSetEntry`
- [Security groups](#security-groups): `Get-ProxmoxFirewallGroup`, `New-ProxmoxFirewallGroup`, `Remove-ProxmoxFirewallGroup`
- [Permissions](#permissions)
- [Caveats](#caveats)

---

## Firewall levels

Proxmox keeps a separate firewall configuration at each level. The rule, option, and IP set commands share these parameters to choose one:

| Parameter | Default | Description |
| --- | --- | --- |
| `-Scope` | `VM` if `-VMId` is given, otherwise `Cluster` | `Cluster` (datacenter-wide, API path `/cluster/firewall`), `Node` (the Proxmox host itself, `/nodes/{node}/firewall`), `VM` (`/nodes/{node}/qemu/{vmid}/firewall`), or `Container` (`/nodes/{node}/lxc/{vmid}/firewall`). |
| `-VMId` | | VM or container ID. Accepted from the pipeline by property name, so `Get-ProxmoxVM web01 \| Get-ProxmoxFirewallRule` works. Containers also need `-Scope Container`. |
| `-Node` | connection default node | Node of the VM or container, or the node for `-Scope Node`. Not used at cluster level. Accepted from the pipeline. |
| `-Group` | | Rule commands only: work on the rules of this security group (`/cluster/firewall/groups/{group}`) instead. |
| `-Connection` | default connection | Connection to use. Accepted from the pipeline. |

Every object the commands return carries `Scope`, `VMId`, `Node`, `Group` (rules), and `Connection`, so it can be piped straight into the matching `Set-` or `Remove-` command. Cluster-level objects have empty `VMId` and `Node`.

## Turning the firewall on

Traffic to a VM is only filtered when **all three** of these are enabled:

1. The cluster (datacenter) firewall: `Set-ProxmoxFirewallOption -Enabled $true`. It's off by default. While it's off, no firewall rules are applied anywhere, including on nodes and guests.
2. The VM's or container's firewall: `Set-ProxmoxFirewallOption -VMId 101 -Enabled $true` (off by default).
3. The firewall flag on each network adapter that should be filtered: `firewall=1` on `net0` and so on. Set it with `-Firewall` on `New-ProxmoxVM`, `Add-ProxmoxVMNetworkAdapter`, `Set-ProxmoxVMNetworkAdapter`, `New-ProxmoxContainer`, or the container network adapter commands.

Node firewalls are on by default once the cluster firewall is on. With the cluster firewall on and its default input policy `DROP`, Proxmox still allows the web interface (port 8006) and SSH from the cluster's local network, but **check that your own access is covered before enabling it**, especially if you manage Proxmox from another network.

```powershell
# Allow management from the admin network, then switch the cluster firewall on
New-ProxmoxFirewallRule -Direction In -Action Accept -Macro SSH -Source 192.168.10.0/24
New-ProxmoxFirewallRule -Direction In -Action Accept -Protocol tcp -DestinationPort 8006 -Source 192.168.10.0/24
Set-ProxmoxFirewallOption -Enabled $true

# Protect VM 101: allow HTTPS in, drop everything else
New-ProxmoxFirewallRule -VMId 101 -Direction In -Action Accept -Macro HTTPS
Set-ProxmoxFirewallOption -VMId 101 -Enabled $true -PolicyIn Drop

# Set the firewall flag on net0; the adapter's other settings and MAC address are kept
Set-ProxmoxVMNetworkAdapter -VMId 101 -Index 0 -Firewall
```

---

## Rules

Proxmox checks rules from the top (position 0) down and applies the first one that matches; traffic that matches no rule gets the default policy from the options. Rules can accept, drop, or reject traffic, or apply a [security group](#security-groups) (a rule with `Direction` `Group`).

### Get-ProxmoxFirewallRule

Lists the rules at one level, sorted by position. Takes the [level parameters](#firewall-levels) including `-Group`.

Output: `PSProxmox.FirewallRule` with `Position`, `Enabled`, `Direction` (`In`, `Out`, or `Group`), `Action` (`ACCEPT`, `DROP`, `REJECT`, or the security group name for group rules), `Macro`, `Protocol`, `Source`, `Destination`, `SourcePort`, `DestinationPort`, `IcmpType`, `Interface`, `Log`, `Comment`, `Scope`, `VMId`, `Node`, `Group`, and `Connection`.

```powershell
Get-ProxmoxFirewallRule                                   # cluster rules
Get-ProxmoxVM web01 | Get-ProxmoxFirewallRule             # VM rules
Get-ProxmoxFirewallRule -Scope Container -VMId 200
Get-ProxmoxFirewallRule -Scope Node -Node pve02
Get-ProxmoxFirewallRule -Group webservers
```

### New-ProxmoxFirewallRule

Adds a rule. New rules are enabled, and Proxmox adds them at the top (position 0); `-Position` moves the new rule further down straight after creating it. Takes the [level parameters](#firewall-levels) including `-Group`.

| Parameter | Default | Description |
| --- | --- | --- |
| `-Direction` | *required* | `In` or `Out` (sent as `type=in`/`out`). Not used with `-SecurityGroup`. |
| `-Action` | *required* | `Accept`, `Drop`, or `Reject` (sent as `ACCEPT`/`DROP`/`REJECT`). Not used with `-SecurityGroup`. |
| `-SecurityGroup` | | Apply this security group instead: creates a rule with `type=group` and the group name as action. |
| `-Macro` | | Service macro, for example `SSH`, `HTTP`, `HTTPS`, `DNS`, `Ping`. |
| `-Protocol` | | `tcp`, `udp`, `icmp`, or a protocol number. |
| `-Source`, `-Destination` | | Address, CIDR network, range, comma-separated list, IP set (`+name`), or alias. |
| `-SourcePort`, `-DestinationPort` | | Port, range (`1024:65535`), list, or service name. Need `-Protocol tcp`/`udp`. |
| `-Interface` | | Only match this interface; for guests use the adapter key, for example `net0`. |
| `-Log` | | `emerg`, `alert`, `crit`, `err`, `warning`, `notice`, `info`, `debug`, or `nolog`. |
| `-Comment` | | Comment. |
| `-Disabled` | | Create the rule disabled. |
| `-Position` | `0` | Where to insert the rule. A position past the end puts it at the bottom. |
| `-PassThru` | | Return the created rule. |

```powershell
New-ProxmoxFirewallRule -VMId 101 -Direction In -Action Accept -Macro HTTPS -Comment 'Web traffic'
New-ProxmoxFirewallRule -Direction In -Action Accept -Protocol tcp -DestinationPort 22 -Source 10.0.0.0/24 -Position 2 -PassThru
Get-ProxmoxVM web* | New-ProxmoxFirewallRule -SecurityGroup webservers
New-ProxmoxFirewallRule -Group webservers -Direction In -Action Accept -Macro HTTP
```

### Set-ProxmoxFirewallRule

Changes the rule at `-Position` (accepted from the pipeline, together with the level properties). Only the parameters you pass change; an empty string removes `-Macro`, `-Protocol`, `-Source`, `-Destination`, `-SourcePort`, `-DestinationPort`, `-Interface`, `-Log`, or `-Comment`.

| Parameter | Description |
| --- | --- |
| `-Position` | Rule to change. |
| `-Enabled` | `$true` or `$false`. |
| `-Action` | `Accept`, `Drop`, or `Reject`. |
| `-Macro`, `-Protocol`, `-Source`, `-Destination`, `-SourcePort`, `-DestinationPort`, `-Interface`, `-Log`, `-Comment` | New values, or `''` to remove. |
| `-MoveTo` | Move the rule so it ends up at this position. Sent as a separate request after the other changes, because Proxmox ignores other settings in a move. |
| `-PassThru` | Return the changed rule. |

```powershell
Set-ProxmoxFirewallRule -VMId 101 -Position 0 -Enabled $false
Get-ProxmoxFirewallRule | Where-Object Comment -eq 'temp' | Set-ProxmoxFirewallRule -Enabled $false
Set-ProxmoxFirewallRule -Position 5 -MoveTo 0 -PassThru
```

### Remove-ProxmoxFirewallRule

Deletes the rule at `-Position`. Deleting a rule moves the rules below it up, so piped rules are collected first and deleted from the highest position down. Supports `-WhatIf` and `-Confirm`.

```powershell
Remove-ProxmoxFirewallRule -VMId 101 -Position 3
Get-ProxmoxFirewallRule -VMId 101 | Where-Object { -not $_.Enabled } | Remove-ProxmoxFirewallRule
```

---

## Options

### Get-ProxmoxFirewallOption

Gets the firewall settings at one level (`-Scope`, `-VMId`, `-Node`). Settings that aren't set show the Proxmox default.

Output: `PSProxmox.FirewallOption` with `Scope`, `VMId`, `Node`, `Options` (the raw settings returned by Proxmox), `Connection`, and:

| Level | Properties (Proxmox option) |
| --- | --- |
| Cluster | `Enabled` (`enable`, default off), `PolicyIn` (`policy_in`, default `DROP`), `PolicyOut` (`policy_out`, default `ACCEPT`), `PolicyForward` (`policy_forward`), `Ebtables` (`ebtables`, default on), `LogRateLimit` (`log_ratelimit`) |
| Node | `Enabled` (default on), `LogLevelIn`, `LogLevelOut`, `LogLevelForward` (default `nolog`), `Ndp` (default on), `SmurfFilter` (`nosmurfs`), `TcpFlagsFilter` (`tcpflags`), `Nftables` (`nftables`), `ConntrackMax` (`nf_conntrack_max`) |
| VM, Container | `Enabled` (default off), `PolicyIn` (default `DROP`), `PolicyOut` (default `ACCEPT`), `LogLevelIn`, `LogLevelOut` (default `nolog`), `Dhcp` (default off), `Ndp` (default on), `RouterAdvertisement` (`radv`), `MacFilter` (default on), `IPFilter` (default off) |

```powershell
Get-ProxmoxFirewallOption
Get-ProxmoxVM web01 | Get-ProxmoxFirewallOption
Get-ProxmoxFirewallOption -Scope Node -Node pve02
```

### Set-ProxmoxFirewallOption

Changes firewall settings. Only the parameters you pass change, and a parameter that doesn't apply to the chosen level is rejected before anything is sent.

| Parameter | Levels | Description |
| --- | --- | --- |
| `-Enabled` | all | Turn the firewall at this level on or off. See [Turning the firewall on](#turning-the-firewall-on). |
| `-PolicyIn`, `-PolicyOut` | Cluster, VM, Container | `Accept`, `Drop`, or `Reject` for traffic no rule matches. |
| `-LogLevelIn`, `-LogLevelOut` | Node, VM, Container | Log level for traffic that hits the default policy. |
| `-Dhcp` | VM, Container | Allow DHCP. |
| `-Ndp` | Node, VM, Container | Allow IPv6 Neighbor Discovery. |
| `-RouterAdvertisement` | VM, Container | Allow the guest to send IPv6 router advertisements. |
| `-MacFilter` | VM, Container | Drop traffic with a spoofed source MAC address. |
| `-IPFilter` | VM, Container | Only allow the guest's own IP addresses (the `ipfilter-net*` IP sets). |
| `-Ebtables` | Cluster | Enable ebtables rules cluster-wide. |
| `-Option` | all | Any other Proxmox option, as a hashtable of raw names and values, for example `@{ nosmurfs = 1; tcpflags = 1 }`. |
| `-PassThru` | | Return the updated options. |

```powershell
Set-ProxmoxFirewallOption -VMId 101 -Enabled $true -PolicyIn Drop
Set-ProxmoxFirewallOption -Scope Container -VMId 200 -MacFilter $true -IPFilter $true
Set-ProxmoxFirewallOption -Scope Node -Option @{ tcpflags = 1 } -PassThru
```

---

## IP sets

An IP set is a named list of addresses and networks that rules refer to as `+name` in `-Source` or `-Destination`. IP sets exist at cluster level (usable everywhere) and per VM or container; nodes have none. The IP set commands take `-Scope` (`Cluster`, `VM`, or `Container`), `-VMId`, `-Node`, and `-Connection`.

### Get-ProxmoxFirewallIPSet

Lists IP sets with their entries. `-Name` filters by name and supports wildcards; an exact name that isn't found is reported as an error.

Output: `PSProxmox.FirewallIPSet` with `Name`, `Comment`, `EntryCount`, `Entries`, `Scope`, `VMId`, `Node`, and `Connection`. Each entry is a `PSProxmox.FirewallIPSetEntry` with `IPSetName`, `CIDR`, `NoMatch`, `Comment`, and the same level properties.

```powershell
Get-ProxmoxFirewallIPSet
(Get-ProxmoxFirewallIPSet -Name trusted).Entries
Get-ProxmoxFirewallIPSet -VMId 101
```

### New-ProxmoxFirewallIPSet

Creates an empty IP set. `-Name` is 2 to 64 letters, digits, `-`, or `_`, starting with a letter. `-Comment` adds a description; `-PassThru` returns the new set.

```powershell
New-ProxmoxFirewallIPSet -Name trusted -Comment 'Admin networks'
New-ProxmoxFirewallIPSet -Name allowed -VMId 101
```

### Remove-ProxmoxFirewallIPSet

Deletes an IP set. Proxmox refuses to delete a set that still has entries; `-Force` (sent as `force=1`) deletes it with its entries. Asks for confirmation unless you pass `-Confirm:$false`. Change rules that refer to the set first.

```powershell
Remove-ProxmoxFirewallIPSet -Name old-office -Force
```

### Add-ProxmoxFirewallIPSetEntry

Adds entries to an IP set. `-CIDR` takes several addresses or networks; `-Comment` applies to all of them; `-NoMatch` adds them as exceptions (addresses excluded from the set). The IP set name is accepted from the pipeline.

```powershell
Add-ProxmoxFirewallIPSetEntry -Name trusted -CIDR 10.0.0.0/24, 192.168.1.10 -Comment 'Office'
Add-ProxmoxFirewallIPSetEntry -Name trusted -CIDR 10.0.0.66 -NoMatch
```

### Remove-ProxmoxFirewallIPSetEntry

Removes entries from an IP set. `-CIDR` must match the entry as Proxmox lists it. Accepts entries from `Get-ProxmoxFirewallIPSet` on the pipeline.

```powershell
Remove-ProxmoxFirewallIPSetEntry -Name trusted -CIDR 192.168.1.10
(Get-ProxmoxFirewallIPSet -Name trusted).Entries | Where-Object Comment -eq 'Temp' | Remove-ProxmoxFirewallIPSetEntry
```

---

## Security groups

A security group is a named, reusable set of rules defined at cluster level. Add rules to it with `New-ProxmoxFirewallRule -Group`, and apply it anywhere with `New-ProxmoxFirewallRule -SecurityGroup`.

### Get-ProxmoxFirewallGroup

Lists security groups with their rules. `-Name` filters by name and supports wildcards.

Output: `PSProxmox.FirewallGroup` with `Name`, `Comment`, `RuleCount`, `Rules` (`PSProxmox.FirewallRule` objects), and `Connection`.

```powershell
Get-ProxmoxFirewallGroup
(Get-ProxmoxFirewallGroup -Name webservers).Rules
```

### New-ProxmoxFirewallGroup

Creates an empty security group. `-Name` is 2 to 18 letters, digits, `-`, or `_`, starting with a letter. `-Comment` adds a description; `-PassThru` returns the new group.

```powershell
New-ProxmoxFirewallGroup -Name webservers -Comment 'HTTP and HTTPS'
New-ProxmoxFirewallRule -Group webservers -Direction In -Action Accept -Macro HTTP
New-ProxmoxFirewallRule -Group webservers -Direction In -Action Accept -Macro HTTPS
Get-ProxmoxVM web* | New-ProxmoxFirewallRule -SecurityGroup webservers
```

### Remove-ProxmoxFirewallGroup

Deletes a security group. Proxmox only deletes empty groups; `-Force` deletes the group's rules first. The group must not be in use: remove the rules that apply it (`Direction` `Group`) first, because Proxmox doesn't check this when deleting. Asks for confirmation unless you pass `-Confirm:$false`.

```powershell
Get-ProxmoxVM | Get-ProxmoxFirewallRule | Where-Object Action -eq oldgroup | Remove-ProxmoxFirewallRule
Remove-ProxmoxFirewallGroup -Name oldgroup -Force
```

---

## Permissions

Based on the Proxmox VE firewall API source (`pve-firewall`):

| Commands | Level | Privilege | Built-in roles |
| --- | --- | --- | --- |
| `Get-ProxmoxFirewallRule`, `Get-ProxmoxFirewallOption`, `Get-ProxmoxFirewallIPSet` | VM, Container | `VM.Audit` on `/vms/{vmid}` | `PVEAuditor` |
| Same | Node | `Sys.Audit` on `/nodes/{node}` | `PVEAuditor` |
| Same, plus `Get-ProxmoxFirewallGroup` | Cluster, security groups | `Sys.Audit` on `/` | `PVEAuditor` |
| `New-`, `Set-`, `Remove-ProxmoxFirewallRule`, `Set-ProxmoxFirewallOption`, IP set changes | VM, Container | `VM.Config.Network` on `/vms/{vmid}` | `PVEVMAdmin` |
| Same | Node | `Sys.Modify` on `/nodes/{node}` | `Administrator` only |
| Same, plus `New-`/`Remove-ProxmoxFirewallGroup` | Cluster, security groups | `Sys.Modify` on `/` | `Administrator` only |

Rules that use IP sets or aliases may need extra privileges on those objects in newer Proxmox versions (SDN-scoped IP sets need `SDN.Audit`/`SDN.Allocate`); this page doesn't cover SDN VNet firewalls.

## Caveats

- **Positions shift.** Proxmox identifies rules only by position. Adding a rule moves the rules below it down; deleting one moves them up. Re-read rules with `Get-ProxmoxFirewallRule` before changing them by position, and pipe rules rather than reusing old positions.
- **Moving rules.** Proxmox inserts a moved rule *before* the rule at the target position. `Set-ProxmoxFirewallRule -MoveTo` and `New-ProxmoxFirewallRule -Position` adjust for this, so the rule ends up at the position you asked for.
- **Locking yourself out.** Enabling the cluster firewall with `PolicyIn` `DROP` blocks anything not allowed by a rule. Proxmox allows the web interface and SSH from the cluster's local network, but add rules for other management networks first.
- **Containers on the pipeline.** Piping `Get-ProxmoxContainer` output into these commands needs `-Scope Container`; without it, the ID is treated as a VM.
- **Default options.** Options that were never set show Proxmox's documented defaults. These have changed between Proxmox versions; the raw `Options` property shows what's actually configured.
- **Changes apply quickly but not instantly.** The `pve-firewall` service applies configuration changes within about 10 seconds.
