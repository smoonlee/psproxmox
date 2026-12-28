function Measure-ProxmoxContainer {
    <#
    .SYNOPSIS
    Summarizes the resource usage of a Proxmox LXC container.

    .DESCRIPTION
    Summarizes a container's CPU, memory, network, and disk usage over a period from Proxmox's usage history, with the individual samples in the Samples property.

    .PARAMETER VMId
    ID of the container. Accepted from the pipeline by property name, so objects from Get-ProxmoxContainer can be piped in.

    .PARAMETER Node
    Proxmox node the container is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or its name. Defaults to the default connection. Accepted from the pipeline by property name.

    .PARAMETER Timeframe
    Period to summarize: Hour (default), Day, Week, Month, or Year. Longer periods have coarser samples.

    .PARAMETER Consolidation
    How Proxmox combines readings into each sample: Average (default) or Maximum.

    .EXAMPLE
    Get-ProxmoxContainer | Measure-ProxmoxContainer -Timeframe Day

    Summarizes the past day of every container.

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
        Get-ProxmoxGuestMeasurement -Connection $resolvedConnection -Node $resolvedNode -VMId $VMId -GuestType lxc -Timeframe $Timeframe -Consolidation $Consolidation
    }
}