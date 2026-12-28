function Add-ProxmoxHAResource {
    <#
    .SYNOPSIS
    Puts a VM or container under Proxmox high-availability management.

    .DESCRIPTION
    Adds a guest to the HA manager, which restarts it on another node if its node fails, like making a VM highly available in a Hyper-V failover cluster. The guest's disks must be on shared or replicated storage. Without -GuestType, Proxmox looks up whether the ID is a VM or a container. Node preferences are configured with HA rules in Proxmox VE 9, which replace HA groups.

    .PARAMETER VMId
    ID of the VM or container. Accepted from the pipeline by property name.

    .PARAMETER GuestType
    VM or Container, used to build the resource ID (vm:101 or ct:101). If omitted, Proxmox detects the type from the ID.

    .PARAMETER State
    Requested state: Started (keep running), Stopped (keep stopped but managed), Disabled (stopped and not recovered), or Ignored (not managed by HA for now).

    .PARAMETER MaxRestart
    How many times HA tries to restart the guest on the same node after a failed start. Proxmox's default is 1.

    .PARAMETER MaxRelocate
    How many times HA tries to move the guest to another node after failed restarts. Proxmox's default is 1.

    .PARAMETER Failback
    Whether the guest moves back to its preferred node (from node affinity rules) when that node comes back. Proxmox's default is $true.

    .PARAMETER Comment
    Description of the resource.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER PassThru
    Return the created HA resource.

    .EXAMPLE
    Add-ProxmoxHAResource -VMId 101 -MaxRestart 2 -PassThru

    Makes VM 101 highly available, allowing two restarts before relocating it.

    .EXAMPLE
    Get-ProxmoxContainer -Name dns* | Add-ProxmoxHAResource

    Makes the DNS containers highly available.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('PSProxmox.HAResource')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(1, 999999999)]
        [int] $VMId,

        [ValidateSet('VM', 'Container')]
        [string] $GuestType,

        [ValidateSet('Started', 'Stopped', 'Disabled', 'Ignored')]
        [string] $State = 'Started',

        [ValidateRange(0, 10)]
        [int] $MaxRestart,

        [ValidateRange(0, 10)]
        [int] $MaxRelocate,

        [bool] $Failback,

        [string] $Comment,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [switch] $PassThru
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $sid = Resolve-ProxmoxHASid -VMId $VMId -GuestType $GuestType

        $body = @{ sid = $sid; state = $State.ToLowerInvariant() }
        if ($PSBoundParameters.ContainsKey('MaxRestart')) { $body.max_restart = $MaxRestart }
        if ($PSBoundParameters.ContainsKey('MaxRelocate')) { $body.max_relocate = $MaxRelocate }
        if ($PSBoundParameters.ContainsKey('Failback')) { $body.failback = $Failback }
        if ($Comment) { $body.comment = $Comment }

        if ($PSCmdlet.ShouldProcess($sid, 'Add guest to Proxmox high availability')) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path '/cluster/ha/resources' -Body $body | Out-Null
            if ($PassThru) {
                Get-ProxmoxHAResource -VMId $VMId -Connection $resolvedConnection
            }
        }
    }
}
