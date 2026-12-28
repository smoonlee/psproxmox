function Get-ProxmoxContainerSnapshot {
    <#
    .SYNOPSIS
    Gets the snapshots of a Proxmox LXC container.

    .DESCRIPTION
    Returns the snapshots of a container, oldest first, similar to Hyper-V's Get-VMSnapshot. Each snapshot shows its name, creation time, parent snapshot, and notes.

    .PARAMETER VMId
    ID of the container. Accepted from the pipeline by property name, so objects from Get-ProxmoxContainer can be piped in.

    .PARAMETER Node
    Proxmox node the container is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Name
    Names of the snapshots to get. Supports wildcards. An exact name that matches no snapshot writes an error.

    .EXAMPLE
    Get-ProxmoxContainerSnapshot -VMId 200

    Lists the snapshots of container 200.

    .EXAMPLE
    Get-ProxmoxContainer | Get-ProxmoxContainerSnapshot | Where-Object CreationTime -LT (Get-Date).AddDays(-30)

    Finds container snapshots older than 30 days.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    [OutputType('PSProxmox.ContainerSnapshot')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [SupportsWildcards()]
        [string[]] $Name
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection

        foreach ($snapshot in Get-ProxmoxSnapshotEntry -Connection $resolvedConnection -Node $resolvedNode -VMId $VMId -GuestType lxc -Name $Name) {
            [pscustomobject][ordered]@{
                PSTypeName = 'PSProxmox.ContainerSnapshot'
                VMId = $VMId
                Node = $resolvedNode
                Name = $snapshot.name
                CreationTime = ConvertFrom-ProxmoxEpoch -Value $snapshot.snaptime
                ParentSnapshotName = $snapshot.parent
                Notes = $snapshot.description
                Connection = $resolvedConnection.Id
            }
        }
    }
}
