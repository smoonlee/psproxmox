function Backup-ProxmoxVM {
    <#
    .SYNOPSIS
    Backs up a Proxmox virtual machine or container.

    .DESCRIPTION
    Runs a vzdump backup of a VM or container to a backup storage. Snapshot mode backs up a running guest without stopping it.

    .PARAMETER VMId
    ID of the VM or container to back up. Accepted from the pipeline by property name.

    .PARAMETER Node
    Node the guest is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Storage
    Backup storage, for example local. Defaults to the node's default backup storage.

    .PARAMETER Mode
    Snapshot (default) backs up a running guest live; Suspend pauses it briefly; Stop shuts it down for the backup and starts it again.

    .PARAMETER Compression
    Zstd (default), Gzip, Lzo, or None.

    .PARAMETER Notes
    Notes for the backup. Proxmox replaces {{guestname}}, {{node}}, {{vmid}}, and {{cluster}}.

    .PARAMETER Protected
    Protect the backup from deletion and pruning.

    .PARAMETER PassThru
    Wait for the backup and return it.

    .PARAMETER Wait
    Wait for the backup to finish and return its status.

    .PARAMETER TimeoutSeconds
    Maximum time to wait. Defaults to 3600 seconds.

    .EXAMPLE
    Backup-ProxmoxVM -VMId 101 -Storage local -PassThru

    Backs up VM 101 to the local storage and returns the backup.

    .EXAMPLE
    Get-ProxmoxVM web* | Backup-ProxmoxVM -Storage nfs-backups -Notes '{{guestname}} before upgrade' -Wait

    Backs up all web VMs.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('PSProxmox.Backup')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [string] $Storage,

        [ValidateSet('Snapshot', 'Suspend', 'Stop')]
        [string] $Mode = 'Snapshot',

        [ValidateSet('Zstd', 'Gzip', 'Lzo', 'None')]
        [string] $Compression = 'Zstd',

        [string] $Notes,

        [switch] $Protected,

        [switch] $PassThru,

        [switch] $Wait,

        [int] $TimeoutSeconds = 3600
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection

        $body = @{
            vmid = $VMId
            mode = $Mode.ToLowerInvariant()
            compress = if ($Compression -eq 'None') { '0' } else { $Compression.ToLowerInvariant() }
        }
        if ($Storage) { $body.storage = $Storage }
        if ($Notes) { $body['notes-template'] = $Notes }
        if ($Protected) { $body.protected = $true }

        $target = if ($Storage) { $Storage } else { 'the default backup storage' }
        if ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId", "Back up to $target")) {
            $startedAt = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - 5
            $upid = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path "/nodes/$resolvedNode/vzdump" -Body $body
            $task = $null
            if ($upid -and ($Wait -or $PassThru)) {
                $task = Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $resolvedNode -UPID $upid -TimeoutSeconds $TimeoutSeconds
            }

            if ($PassThru) {
                $backupParameters = @{ VMId = $VMId; Node = $resolvedNode; Connection = $resolvedConnection }
                if ($Storage) { $backupParameters.Storage = $Storage }
                Get-ProxmoxBackup @backupParameters |
                    Where-Object { $_.CreationTime -and ([DateTimeOffset] $_.CreationTime).ToUnixTimeSeconds() -ge $startedAt } |
                    Select-Object -First 1
            }
            elseif ($Wait) {
                $task
            }
            else {
                $upid
            }
        }
    }
}