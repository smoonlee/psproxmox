function Measure-ProxmoxVM {
    <#
    .SYNOPSIS
    Summarizes the resource usage of a Proxmox virtual machine.

    .DESCRIPTION
    Summarizes a VM's CPU, memory, network, and disk usage over a period from Proxmox's usage history, similar to Hyper-V's Measure-VM. The result includes averages, maximums, and totals, plus the individual samples in the Samples property for charting or export.

    .PARAMETER VMId
    ID of the VM. Accepted from the pipeline by property name.

    .PARAMETER Node
    Node the VM is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or its name. Defaults to the default connection. Accepted from the pipeline by property name.

    .PARAMETER Timeframe
    Period to summarize: Hour (default), Day, Week, Month, or Year. Longer periods have coarser samples.

    .PARAMETER Consolidation
    How Proxmox combines readings into each sample: Average (default) or Maximum.

    .EXAMPLE
    Measure-ProxmoxVM -VMId 100 -Timeframe Day

    Summarizes the past day of VM 100.

    .EXAMPLE
    Get-ProxmoxVM | Measure-ProxmoxVM | Sort-Object AverageCPUUsage -Descending | Select-Object -First 5 VMId, AverageCPUUsage

    Lists the five busiest VMs over the past hour.

    .EXAMPLE
    (Measure-ProxmoxVM -VMId 100 -Timeframe Week).Samples | Export-Csv vm100.csv

    Exports a week of samples to a CSV file.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    [OutputType('PSProxmox.Measurement')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [ValidateSet('Hour', 'Day', 'Week', 'Month', 'Year')]
        [string] $Timeframe = 'Hour',

        [ValidateSet('Average', 'Maximum')]
        [string] $Consolidation = 'Average'
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        Get-ProxmoxGuestMeasurement -Connection $resolvedConnection -Node $resolvedNode -VMId $VMId -GuestType qemu -Timeframe $Timeframe -Consolidation $Consolidation
    }
}