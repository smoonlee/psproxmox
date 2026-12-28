function Remove-ProxmoxBackup {
    <#
    .SYNOPSIS
    Deletes a Proxmox backup.

    .DESCRIPTION
    Deletes a backup from its storage. Protected backups cannot be deleted. Asks for confirmation unless -Confirm:$false is used.

    .PARAMETER VolumeId
    Volume ID of the backup. Accepted from the pipeline by property name.

    .PARAMETER Node
    Node the storage is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Get-ProxmoxBackup -VMId 101 | Select-Object -Skip 3 | Remove-ProxmoxBackup

    Keeps the three newest backups of VM 101 and deletes the rest.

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
        [object] $Connection
    )

    process {
        if ($VolumeId -notmatch '^([^:]+):backup/') {
            throw "'$VolumeId' isn't a backup volume ID such as local:backup/vzdump-qemu-101-....vma.zst."
        }
        $storage = $Matches[1]

        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        if ($PSCmdlet.ShouldProcess("$resolvedNode/$VolumeId", 'Delete backup')) {
            $result = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Delete -Path "/nodes/$resolvedNode/storage/$storage/content/$([uri]::EscapeDataString($VolumeId))"
            if ($result -like 'UPID:*') {
                Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $resolvedNode -UPID $result | Out-Null
            }
        }
    }
}