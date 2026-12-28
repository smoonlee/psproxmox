function New-ProxmoxStorage {
    <#
    .SYNOPSIS
    Adds a storage definition to Proxmox.

    .DESCRIPTION
    Adds a storage to the cluster-wide storage configuration (Datacenter > Storage in the web UI), for example a local directory, an NFS or SMB/CIFS share, an LVM or LVM-thin volume group, a ZFS pool, a Proxmox Backup Server datastore, Ceph RBD or CephFS, or an iSCSI target. Each type needs its own connection settings: Dir needs -Path; Nfs needs -Server and -Export; Cifs needs -Server and -Share; Lvm needs -VolumeGroup; LvmThin needs -VolumeGroup and -ThinPool; ZfsPool needs -Pool; Pbs needs -Server, -Datastore, and -Credential; Iscsi needs -Portal and -Target. Rbd and CephFs need nothing extra for a Ceph cluster managed by Proxmox; use -Monitors for an external Ceph cluster. Network storage is mounted under /mnt/pve/<name> unless you give -Path. This only adds the definition: the volume group, pool, share, or datastore must already exist.

    .PARAMETER Name
    ID of the new storage, for example nas-backup. Must start with a letter.

    .PARAMETER Type
    Storage type: Dir, Nfs, Cifs, Lvm, LvmThin, ZfsPool, Pbs, Rbd, CephFs, or Iscsi.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Content
    Content types the storage may hold: images (VM disks), rootdir (container volumes), iso, vztmpl (container templates), backup, snippets, or import. Proxmox picks a default for the type if omitted.

    .PARAMETER Nodes
    Nodes the storage is available on. Defaults to all nodes.

    .PARAMETER Shared
    Mark the storage as shared, meaning every node sees the same data, for example a directory on a cluster file system. Network storage types are shared automatically.

    .PARAMETER Disabled
    Add the storage disabled.

    .PARAMETER Path
    Dir: the local directory. Nfs, Cifs, CephFs: the mount point; defaults to /mnt/pve/<name>.

    .PARAMETER Server
    Nfs, Cifs, Pbs: host name or IP address of the server.

    .PARAMETER Export
    Nfs: the exported path on the server, for example /srv/pve.

    .PARAMETER Share
    Cifs: the SMB share name.

    .PARAMETER Credential
    Cifs, Pbs: user name and password (for Proxmox Backup Server, the user such as backup@pbs or an API token ID such as backup@pbs!pve with its secret as the password).

    .PARAMETER Domain
    Cifs: the Windows/Active Directory domain of the user.

    .PARAMETER VolumeGroup
    Lvm, LvmThin: the LVM volume group name, for example pve.

    .PARAMETER ThinPool
    LvmThin: the thin pool in the volume group, for example data.

    .PARAMETER Pool
    ZfsPool: the ZFS pool or dataset, for example tank/vm. Rbd: the Ceph pool (Proxmox defaults to rbd).

    .PARAMETER Datastore
    Pbs: the datastore on the Proxmox Backup Server.

    .PARAMETER Fingerprint
    Pbs: SHA-256 fingerprint of the backup server's certificate. Needed unless the certificate is trusted.

    .PARAMETER Namespace
    Pbs, Rbd: the namespace to use within the datastore or pool.

    .PARAMETER Monitors
    Rbd, CephFs: monitor addresses of an external Ceph cluster. Omit for the Ceph cluster managed by Proxmox.

    .PARAMETER Portal
    Iscsi: the iSCSI portal, an IP address or host name with optional port.

    .PARAMETER Target
    Iscsi: the iSCSI target IQN.

    .PARAMETER Options
    Additional storage settings passed to the Proxmox API as they are, for example @{ 'prune-backups' = 'keep-last=7'; port = 8007 }. A key that another parameter already sets is rejected.

    .PARAMETER PassThru
    Return the new storage definition.

    .EXAMPLE
    New-ProxmoxStorage -Name nas -Type Nfs -Server 10.0.0.5 -Export /srv/pve -Content iso, backup

    Adds an NFS share for ISO images and backups on all nodes.

    .EXAMPLE
    New-ProxmoxStorage -Name smb -Type Cifs -Server fs01 -Share pve -Credential (Get-Credential) -Domain LAB -Content backup

    Adds an SMB share from a Windows file server for backups.

    .EXAMPLE
    New-ProxmoxStorage -Name pbs -Type Pbs -Server pbs01 -Datastore main -Credential (Get-Credential 'backup@pbs') -Fingerprint 'AB:CD:...'

    Adds a Proxmox Backup Server datastore.

    .EXAMPLE
    New-ProxmoxStorage -Name fast -Type LvmThin -VolumeGroup nvme -ThinPool data -Content images, rootdir -Nodes pve01 -PassThru

    Adds an existing LVM thin pool on pve01 for VM disks and containers.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('PSProxmox.StorageConfig')]
    param(
        [Parameter(Mandatory)]
        [ValidatePattern('^[a-zA-Z][a-zA-Z0-9_.-]*$')]
        [string] $Name,

        [Parameter(Mandatory)]
        [ValidateSet('Dir', 'Nfs', 'Cifs', 'Lvm', 'LvmThin', 'ZfsPool', 'Pbs', 'Rbd', 'CephFs', 'Iscsi')]
        [string] $Type,

        [object] $Connection,

        [ValidateSet('images', 'iso', 'vztmpl', 'backup', 'rootdir', 'snippets', 'import')]
        [string[]] $Content,

        [string[]] $Nodes,

        [switch] $Shared,

        [switch] $Disabled,

        [string] $Path,

        [string] $Server,

        [string] $Export,

        [string] $Share,

        [pscredential] $Credential,

        [string] $Domain,

        [string] $VolumeGroup,

        [string] $ThinPool,

        [string] $Pool,

        [string] $Datastore,

        [string] $Fingerprint,

        [string] $Namespace,

        [string[]] $Monitors,

        [string] $Portal,

        [string] $Target,

        [hashtable] $Options,

        [switch] $PassThru
    )

    $required = @{
        Dir = @('Path')
        Nfs = @('Server', 'Export')
        Cifs = @('Server', 'Share')
        Lvm = @('VolumeGroup')
        LvmThin = @('VolumeGroup', 'ThinPool')
        ZfsPool = @('Pool')
        Pbs = @('Server', 'Datastore', 'Credential')
        Rbd = @()
        CephFs = @()
        Iscsi = @('Portal', 'Target')
    }
    $allowed = @{
        Dir = @('Path')
        Nfs = @('Server', 'Export', 'Path')
        Cifs = @('Server', 'Share', 'Credential', 'Domain', 'Path')
        Lvm = @('VolumeGroup')
        LvmThin = @('VolumeGroup', 'ThinPool')
        ZfsPool = @('Pool')
        Pbs = @('Server', 'Datastore', 'Credential', 'Fingerprint', 'Namespace')
        Rbd = @('Pool', 'Monitors', 'Namespace')
        CephFs = @('Monitors', 'Path')
        Iscsi = @('Portal', 'Target')
    }
    $typeParameters = 'Path', 'Server', 'Export', 'Share', 'Credential', 'Domain', 'VolumeGroup', 'ThinPool', 'Pool', 'Datastore', 'Fingerprint', 'Namespace', 'Monitors', 'Portal', 'Target'

    $missing = @($required[$Type] | Where-Object { -not $PSBoundParameters.ContainsKey($_) -or -not $PSBoundParameters[$_] })
    if ($missing.Count) {
        throw "$Type storage requires $((@($missing | ForEach-Object { "-$_" })) -join ', ')."
    }
    $notApplicable = @($typeParameters | Where-Object { $PSBoundParameters.ContainsKey($_) -and $_ -notin $allowed[$Type] })
    if ($notApplicable.Count) {
        throw "$((@($notApplicable | ForEach-Object { "-$_" })) -join ', ') can't be used with $Type storage."
    }

    $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection

    $body = @{
        storage = $Name
        type = $Type.ToLowerInvariant()
    }
    if ($Content) { $body.content = @($Content | Select-Object -Unique) }
    if ($Nodes) { $body.nodes = $Nodes }
    if ($Shared) { $body.shared = $true }
    if ($Disabled) { $body.disable = $true }
    if ($Path) { $body.path = $Path }
    if ($Server) { $body.server = $Server }
    if ($Export) { $body.export = $Export }
    if ($Share) { $body.share = $Share }
    if ($Credential) {
        $body.username = $Credential.UserName
        $body.password = $Credential.GetNetworkCredential().Password
    }
    if ($Domain) { $body.domain = $Domain }
    if ($VolumeGroup) { $body.vgname = $VolumeGroup }
    if ($ThinPool) { $body.thinpool = $ThinPool }
    if ($Pool) { $body.pool = $Pool }
    if ($Datastore) { $body.datastore = $Datastore }
    if ($Fingerprint) { $body.fingerprint = $Fingerprint }
    if ($Namespace) { $body.namespace = $Namespace }
    if ($Monitors) { $body.monhost = $Monitors -join ' ' }
    if ($Portal) { $body.portal = $Portal }
    if ($Target) { $body.target = $Target }

    if ($Options) {
        foreach ($key in $Options.Keys) {
            if ($body.ContainsKey($key)) {
                throw "-Options sets '$key', which is already set by another parameter."
            }
            $body[$key] = $Options[$key]
        }
    }

    if ($PSCmdlet.ShouldProcess($Name, "Create $($body.type) storage")) {
        Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path '/storage' -Body $body | Out-Null

        if ($PassThru) {
            $storage = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/storage/$([uri]::EscapeDataString($Name))"
            ConvertTo-ProxmoxStorageConfig -InputObject $storage -Connection $resolvedConnection -Name $Name
        }
    }
}
