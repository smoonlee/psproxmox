function Get-ProxmoxSnapshotEntry {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object] $Connection,

        [Parameter(Mandatory)]
        [string] $Node,

        [Parameter(Mandatory)]
        [int] $VMId,

        [Parameter(Mandatory)]
        [ValidateSet('qemu', 'lxc')]
        [string] $GuestType,

        [string[]] $Name
    )

    $guestLabel = if ($GuestType -eq 'lxc') { 'Container' } else { 'VM' }

    # Proxmox lists the guest's current state as a pseudo-snapshot named 'current'.
    $snapshots = @(@(Invoke-ProxmoxApiRequest -Connection $Connection -Method Get -Path "/nodes/$Node/$GuestType/$VMId/snapshot") |
            Where-Object { $_.name -and $_.name -ne 'current' } |
            Sort-Object { [long] $_.snaptime })

    foreach ($pattern in $Name) {
        if (-not [WildcardPattern]::ContainsWildcardCharacters($pattern) -and -not ($snapshots | Where-Object name -EQ $pattern)) {
            Write-Error -Message "$guestLabel $VMId has no snapshot named '$pattern'." -Category ObjectNotFound -TargetObject $pattern -ErrorId 'SnapshotNotFound'
        }
    }

    foreach ($snapshot in $snapshots) {
        if ($Name -and -not ($Name | Where-Object { $snapshot.name -like $_ })) {
            continue
        }
        $snapshot
    }
}
