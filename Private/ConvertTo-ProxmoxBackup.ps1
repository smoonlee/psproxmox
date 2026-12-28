function ConvertTo-ProxmoxBackup {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object] $Content,

        [Parameter(Mandatory)]
        [string] $Node,

        [Parameter(Mandatory)]
        [object] $Connection
    )

    # Backup names look like 'local:backup/vzdump-qemu-101-2026_12_28-18_00_00.vma.zst'.
    $guestType = if ($Content.volid -match '/vzdump-lxc-') { 'Container' } else { 'VM' }

    [pscustomobject][ordered]@{
        PSTypeName = 'PSProxmox.Backup'
        VolumeId = $Content.volid
        VMId = if ($Content.vmid) { [int] $Content.vmid } elseif ($Content.volid -match 'vzdump-\w+-(\d+)-') { [int] $Matches[1] } else { $null }
        GuestType = $guestType
        Storage = ($Content.volid -split ':')[0]
        Node = $Node
        Format = $Content.format
        SizeBytes = [long] $Content.size
        CreationTime = if ($Content.ctime) { [DateTimeOffset]::FromUnixTimeSeconds([long] $Content.ctime).LocalDateTime } else { $null }
        Notes = $Content.notes
        Protected = "$($Content.protected)" -eq '1'
        Connection = $Connection.Id
    }
}