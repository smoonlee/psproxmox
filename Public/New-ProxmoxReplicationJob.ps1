function New-ProxmoxReplicationJob {
    <#
    .SYNOPSIS
    Creates a Proxmox storage replication job.

    .DESCRIPTION
    Replicates a guest's disks to another node on a schedule, like enabling Hyper-V Replica. All of the guest's disks must be on ZFS storage that exists on both nodes. The job ID is <VMId>-<n>, using the first free number for that guest.

    .PARAMETER VMId
    ID of the VM or container to replicate. Accepted from the pipeline by property name.

    .PARAMETER TargetNode
    Node to replicate to. It must not be the node the guest runs on.

    .PARAMETER Schedule
    When to replicate, in Proxmox calendar event format. Defaults to */15 (every 15 minutes). Examples: */5, hourly, 'mon..fri 22:00'.

    .PARAMETER RateLimitMbps
    Bandwidth limit in megabytes per second.

    .PARAMETER Comment
    Description of the job.

    .PARAMETER Disabled
    Create the job disabled.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER PassThru
    Return the created job.

    .EXAMPLE
    New-ProxmoxReplicationJob -VMId 101 -TargetNode pve02 -PassThru

    Replicates VM 101 to pve02 every 15 minutes.

    .EXAMPLE
    Get-ProxmoxVM -Name sql* | New-ProxmoxReplicationJob -TargetNode pve03 -Schedule '*/5' -RateLimitMbps 50

    Replicates the SQL VMs to pve03 every five minutes at up to 50 MB/s.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('PSProxmox.ReplicationJob')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(1, 999999999)]
        [int] $VMId,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] $TargetNode,

        [ValidateNotNullOrEmpty()]
        [string] $Schedule = '*/15',

        [ValidateRange(1, [double]::MaxValue)]
        [double] $RateLimitMbps,

        [string] $Comment,

        [switch] $Disabled,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [switch] $PassThru
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection

        $usedNumbers = @(Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path '/cluster/replication' |
                Where-Object { "$($_.guest)" -eq "$VMId" -or "$($_.id)" -like "$VMId-*" } |
                ForEach-Object { if ("$($_.jobnum)" -ne '') { [int] $_.jobnum } else { [int] ("$($_.id)" -split '-')[-1] } })
        $jobNumber = 0
        while ($usedNumbers -contains $jobNumber) { $jobNumber++ }
        $jobId = "$VMId-$jobNumber"

        $body = @{
            id = $jobId
            type = 'local'
            target = $TargetNode
            schedule = $Schedule
        }
        if ($PSBoundParameters.ContainsKey('RateLimitMbps')) { $body.rate = $RateLimitMbps.ToString([cultureinfo]::InvariantCulture) }
        if ($Comment) { $body.comment = $Comment }
        if ($Disabled) { $body.disable = $true }

        if ($PSCmdlet.ShouldProcess("$VMId", "Create replication job $jobId to $TargetNode")) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path '/cluster/replication' -Body $body | Out-Null
            if ($PassThru) {
                Get-ProxmoxReplicationJob -Id $jobId -Connection $resolvedConnection
            }
        }
    }
}
