function Restore-ProxmoxBackup {
    <#
    .SYNOPSIS
    Restores a Proxmox backup.

    .DESCRIPTION
    Restores a VM or container backup, either as a new guest or over the original with -Force. Whether the backup is a VM or a container is read from its volume ID. Asks for confirmation unless -Confirm:$false is used.

    .PARAMETER VolumeId
    Volume ID of the backup, for example local:backup/vzdump-qemu-101-2026_12_28-10_00_00.vma.zst. Accepted from the pipeline by property name.

    .PARAMETER Node
    Node to restore on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER VMId
    ID to restore to. Defaults to the ID of the backed-up guest. Alias: NewVMId.

    .PARAMETER Storage
    Storage for the restored disks. Defaults to the storage they were backed up from.

    .PARAMETER Force
    Replace an existing guest with the same ID.

    .PARAMETER Unique
    Give the restored guest new MAC addresses, for when the original still exists.

    .PARAMETER Start
    Start the guest after restoring it.

    .PARAMETER Wait
    Wait for the restore to finish and return its status.

    .PARAMETER TimeoutSeconds
    Maximum time to wait. Defaults to 3600 seconds.

    .EXAMPLE
    Get-ProxmoxBackup -VMId 101 | Select-Object -First 1 | Restore-ProxmoxBackup -VMId 9101 -Unique -Wait

    Restores the latest backup of VM 101 as a new VM 9101.

    .EXAMPLE
    Restore-ProxmoxBackup -VolumeId local:backup/vzdump-qemu-101-2026_12_28-10_00_00.vma.zst -Force -Wait

    Replaces VM 101 with the backup.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [string] $VolumeId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [Alias('NewVMId')]
        [int] $VMId,

        [string] $Storage,

        [switch] $Force,

        [switch] $Unique,

        [switch] $Start,

        [switch] $Wait,

        [int] $TimeoutSeconds = 3600
    )

    process {
        if ($VolumeId -notmatch ':backup/vzdump-(qemu|lxc)-(\d+)-') {
            throw "'$VolumeId' isn't a Proxmox backup volume ID such as local:backup/vzdump-qemu-101-....vma.zst."
        }
        $guestType = $Matches[1]
        $targetId = if ($PSBoundParameters.ContainsKey('VMId')) { $VMId } else { [int] $Matches[2] }

        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection

        $body = @{ vmid = $targetId }
        if ($guestType -eq 'qemu') {
            $body.archive = $VolumeId
        }
        else {
            $body.ostemplate = $VolumeId
            $body.restore = $true
        }
        if ($Storage) { $body.storage = $Storage }
        if ($Force) { $body.force = $true }
        if ($Unique) { $body.unique = $true }
        if ($Start) { $body.start = $true }

        $action = if ($Force) { "Restore $VolumeId, replacing any existing guest $targetId" } else { "Restore $VolumeId as guest $targetId" }
        if ($PSCmdlet.ShouldProcess("$resolvedNode/$targetId", $action)) {
            $upid = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path "/nodes/$resolvedNode/$guestType" -Body $body
            if ($Wait -and $upid) {
                Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $resolvedNode -UPID $upid -TimeoutSeconds $TimeoutSeconds
            }
            else {
                $upid
            }
        }
    }
}