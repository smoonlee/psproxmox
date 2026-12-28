# Architecture

![PSProxmox architecture](images/psproxmox-architecture.svg)

PSProxmox is a thin, PowerShell-native layer over the [Proxmox VE REST API](https://pve.proxmox.com/pve-docs/api-viewer/). Public commands are small; shared work such as authentication, connection resolution, request encoding, and task polling lives in private helpers.

## Repository layout

```text
PSProxmox.psd1        Module manifest (version, exported commands)
PSProxmox.psm1        Loader: dot-sources Private/ then Public/, exports Public/ by file name
PSProxmox.Format.ps1xml  Default table views for VMs, nodes, disks, DVD drives, and snapshots
PSScriptAnalyzerSettings.psd1  Lint rules, run in CI
Public/               One exported command per file, file name = command name
Private/              Internal helpers, not exported
Tests/                Pester unit tests (API mocked)
Tests/Integration/    Opt-in, read-only tests against a real Proxmox host
docs/                 Command reference, architecture, images
```

## Request flow

1. A public command resolves which **connection** to use (`Resolve-ProxmoxConnection`) and, where relevant, which **node** (`Resolve-ProxmoxNode`).
2. It builds an API path and, for writes, a hashtable body using Proxmox's own key names (`cores`, `net0`, `ipconfig0`, …).
3. `Invoke-ProxmoxApiRequest` adds authentication, encodes the request, calls the API over HTTPS, and unwraps the `data` property of Proxmox's response.
4. If the operation started a background task, the command returns its UPID, or with `-Wait` passes it to `Wait-ProxmoxTaskInternal` and returns the final status.

## Connections

`Connect-ProxmoxServer` creates a `PSProxmox.Connection` object and stores it in a module-level registry keyed by `-Name` (or the server name). Several servers or clusters can be connected at the same time.

Commands choose a connection in this order:

1. `-Connection`, given as a connection object or a registered name.
2. The default connection: the first one created, or whichever was last connected with `-Default`.
3. The only connection, if exactly one exists.

Otherwise the command throws. Nodes resolve the same way: `-Node`, then the connection's `-DefaultNode`, otherwise an error.

## Authentication

| Method | How it works |
| --- | --- |
| **API token** (recommended) | Each request carries an `Authorization: PVEAPIToken=user@realm!tokenid=secret` header. Nothing is stored server-side, and no login call is needed. |
| **User and password** | `Connect-ProxmoxServer` posts to `/access/ticket`, stores the returned ticket as a `PVEAuthCookie` cookie on the connection's web session, and keeps the CSRF token. Write requests send the `CSRFPreventionToken` header. Tickets expire after two hours, so PSProxmox logs in again after 90 minutes, and once more if a request is rejected with 401. |
| **Saved credential** | `-CredentialName` loads either of the above from a SecretManagement vault. Connection settings (server, port, default node, certificate check) can be stored as the secret's vault metadata and are used unless passed explicitly. |

Proxmox's token header doesn't follow the `<scheme> <credentials>` format that .NET validates, so requests are sent with `-SkipHeaderValidation`. Token secrets are kept as `SecureString` on the connection, converted to plain text only when building the header, and replaced with `***` in any error message.

API tokens with **Privilege Separation** enabled have only the permissions explicitly granted to the token. Proxmox silently filters list results by permission, so a token without a role sees empty storage and network lists rather than errors.

## Tasks

Operations such as creating, starting, or deleting a VM run as Proxmox tasks and return a UPID immediately. With `-Wait`, PSProxmox polls `/nodes/{node}/tasks/{upid}/status` until the task stops, then:

- returns the status object if `exitstatus` is `OK`;
- throws if the task failed, including Proxmox's exit status in the message;
- throws if `-TimeoutSeconds` passes first. The task keeps running on the server.

## Synchronous and asynchronous changes

Proxmox offers two ways to change a VM's configuration: `PUT .../config`, which waits for the change, and `POST .../config`, which runs it as a task. The Proxmox proxy gives up on a request after about 30 seconds and returns HTTP 596, even though the change carries on. Most changes are quick, so PSProxmox uses `PUT`. Adding and deleting disks can take longer on busy storage, so those use `POST` and wait for the task.

## VM IDs

When `New-ProxmoxVM` is called without `-VMId`, it asks Proxmox for the next free ID via `/cluster/nextid`. If that fails, it falls back to the highest existing ID in `/cluster/resources` plus one, starting at 100. An explicit `-VMId` is checked against `/cluster/resources` first, so the command fails fast instead of partially creating a VM.

## Adding a command

1. Create `Public/Verb-ProxmoxNoun.ps1` containing a single function of the same name, using an approved PowerShell verb.
2. Accept `-Connection` and, for node-scoped resources, `-Node`, and resolve them with `Resolve-ProxmoxConnection` / `Resolve-ProxmoxNode`.
3. Call `Invoke-ProxmoxApiRequest` rather than `Invoke-RestMethod` directly.
4. For state changes, add `SupportsShouldProcess` and wrap the API call in `$PSCmdlet.ShouldProcess(...)`. Offer `-Wait` / `-TimeoutSeconds` if the endpoint returns a UPID.
5. If the command takes `-VMId` from the pipeline, also mark `-Node` and `-Connection` as `ValueFromPipelineByPropertyName` so piped VMs are acted on where they live, and put the body in a `process { }` block.
6. Add the command to `FunctionsToExport` in `PSProxmox.psd1`.
7. Add comment-based help inside the function: `.SYNOPSIS`, `.DESCRIPTION`, a `.PARAMETER` for every parameter, and at least one `.EXAMPLE`. `Tests/Help.Tests.ps1` fails without them.
8. Add Pester tests that mock `Invoke-ProxmoxApiRequest` with `-ModuleName PSProxmox` and assert the method, path, and body sent.
9. Run PSScriptAnalyzer with `PSScriptAnalyzerSettings.psd1`; CI fails on any warning.
10. If the command returns a new object type, give it a `PSTypeName` and a table view in `PSProxmox.Format.ps1xml`.
11. Document it in [commands.md](commands.md) and add an entry to `CHANGELOG.md`.
