function Invoke-ProxmoxBackupPrune {
    <#
    .SYNOPSIS
    Deletes old backups according to retention rules.

    .DESCRIPTION
    Applies retention rules to the backups on a storage, optionally for one guest, and deletes the backups the rules don't keep. Protected backups are never deleted. Without -Keep* parameters, the storage's own retention settings are used. Use -WhatIf to see which backups would be kept and removed. Requires the Datastore.Allocate privilege on the storage, which the PVEDatastoreAdmin role includes. Asks for confirmation unless -Confirm:$false is used.

    .PARAMETER Storage
    Backup storage to prune.

    .PARAMETER VMId
    Only prune backups of this VM or container. Accepted from the pipeline by property name.

    .PARAMETER GuestType
    Only prune backups of VMs or of containers.

    .PARAMETER Node
    Node the storage is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or its name. Defaults to the default connection. Accepted from the pipeline by property name.

    .PARAMETER KeepLast
    Keep this many of the newest backups.

    .PARAMETER KeepHourly
    Keep the newest backup of each of this many hours.

    .PARAMETER KeepDaily
    Keep the newest backup of each of this many days.

    .PARAMETER KeepWeekly
    Keep the newest backup of each of this many weeks.

    .PARAMETER KeepMonthly
    Keep the newest backup of each of this many months.

    .PARAMETER KeepYearly
    Keep the newest backup of each of this many years.

    .PARAMETER KeepAll
    Keep all backups; overrides the other -Keep* settings.

    .PARAMETER PassThru
    Return every backup with what the rules did with it: Keep, Remove, or Protected.

    .EXAMPLE
    Invoke-ProxmoxBackupPrune -Storage local -VMId 101 -KeepLast 3 -WhatIf

    Shows which backups of VM 101 would be deleted when keeping the last three.

    .EXAMPLE
    Invoke-ProxmoxBackupPrune -Storage local -KeepDaily 7 -KeepWeekly 4 -Confirm:$false

    Prunes all backups on local to a week of dailies and a month of weeklies.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    [OutputType('PSProxmox.BackupPruneResult')]
    param(
        [Parameter(Mandatory)]
        [string] $Storage,

        [Parameter(ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [ValidateSet('VM', 'Container')]
        [string] $GuestType,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [ValidateRange(0, 100000)]
        [int] $KeepLast,

        [ValidateRange(0, 100000)]
        [int] $KeepHourly,

        [ValidateRange(0, 100000)]
        [int] $KeepDaily,

        [ValidateRange(0, 100000)]
        [int] $KeepWeekly,

        [ValidateRange(0, 100000)]
        [int] $KeepMonthly,

        [ValidateRange(0, 100000)]
        [int] $KeepYearly,

        [switch] $KeepAll,
        [switch] $PassThru
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        $prunePath = "/nodes/$resolvedNode/storage/$Storage/prunebackups"

        # Without -Keep* parameters, Proxmox applies the storage's own retention settings.
        $query = @{}
        $retention = ConvertTo-ProxmoxPruneSetting -BoundParameters $PSBoundParameters
        if ($retention) { $query['prune-backups'] = $retention }
        if ($PSBoundParameters.ContainsKey('VMId')) { $query.vmid = $VMId }
        if ($GuestType) { $query.type = if ($GuestType -eq 'VM') { 'qemu' } else { 'lxc' } }

        # Ask Proxmox which backups the rules would keep or remove before removing anything.
        $plan = @(Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path $prunePath -Query $query) | Where-Object { $_ }
        $toRemove = @($plan | Where-Object mark -EQ 'remove')

        $results = foreach ($entry in $plan | Sort-Object { [long] $_.ctime } -Descending) {
            [pscustomobject][ordered]@{
                PSTypeName = 'PSProxmox.BackupPruneResult'
                VolumeId = $entry.volid
                VMId = if ($entry.vmid) { [int] $entry.vmid } else { $null }
                CreationTime = ConvertFrom-ProxmoxEpoch -Value $entry.ctime
                Action = switch ($entry.mark) { 'remove' { 'Remove' } 'protected' { 'Protected' } 'renamed' { 'Keep' } default { 'Keep' } }
                Connection = $resolvedConnection.Id
            }
        }

        if (-not $toRemove.Count) {
            Write-Verbose "No backups on $Storage match the removal rules."
        }
        elseif ($PSCmdlet.ShouldProcess("$resolvedNode/$Storage", "Remove $($toRemove.Count) backup(s): $(($toRemove.volid) -join ', ')")) {
            $deleteResult = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Delete -Path $prunePath -Query $query
            if ($deleteResult -like 'UPID:*') {
                Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $resolvedNode -UPID $deleteResult | Out-Null
            }
        }

        if ($PassThru -or $WhatIfPreference) {
            $results
        }
    }
}