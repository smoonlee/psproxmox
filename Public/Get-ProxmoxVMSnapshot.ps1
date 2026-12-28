function Get-ProxmoxVMSnapshot {
    <#
    .SYNOPSIS
    Gets the snapshots of a Proxmox virtual machine.

    .DESCRIPTION
    Returns the snapshots of a VM, oldest first, similar to Hyper-V's Get-VMSnapshot.

    .PARAMETER VMId
    ID of the virtual machine. Accepted from the pipeline by property name, so objects from Get-ProxmoxVM and similar commands can be piped in.

    .PARAMETER Node
    Proxmox node the VM is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Name
    Names of the snapshots to get. Supports wildcards. An exact name that matches no snapshot writes an error.

    .EXAMPLE
    Get-ProxmoxVMSnapshot -VMId 101

    Lists the snapshots of VM 101.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    [OutputType('PSProxmox.VMSnapshot')]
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

        foreach ($snapshot in Get-ProxmoxSnapshotEntry -Connection $resolvedConnection -Node $resolvedNode -VMId $VMId -GuestType qemu -Name $Name) {
            [pscustomobject][ordered]@{
                PSTypeName = 'PSProxmox.VMSnapshot'
                VMId = $VMId
                Node = $resolvedNode
                Name = $snapshot.name
                CreationTime = ConvertFrom-ProxmoxEpoch -Value $snapshot.snaptime
                ParentSnapshotName = $snapshot.parent
                IncludesMemory = "$($snapshot.vmstate)" -eq '1'
                Notes = $snapshot.description
                Connection = $resolvedConnection.Id
            }
        }
    }
}
