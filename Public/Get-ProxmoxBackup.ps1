function Get-ProxmoxBackup {
    <#
    .SYNOPSIS
    Lists Proxmox backups.

    .DESCRIPTION
    Lists vzdump backups on a node's backup storage, newest first. Without -Storage, every active storage that holds backups is searched.

    .PARAMETER VMId
    Only list backups of this VM or container. Accepted from the pipeline by property name.

    .PARAMETER Node
    Node to list backups on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Storage
    Storage to list. Defaults to all active backup storage on the node.

    .EXAMPLE
    Get-ProxmoxBackup

    Lists all backups on the default node.

    .EXAMPLE
    Get-ProxmoxVM web01 | Get-ProxmoxBackup | Select-Object -First 1

    Gets the latest backup of web01.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    [OutputType('PSProxmox.Backup')]
    param(
        [Parameter(ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [string] $Storage
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection

        $storages = if ($Storage) {
            @($Storage)
        }
        else {
            @(Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/nodes/$resolvedNode/storage" -Query @{ content = 'backup' } |
                Where-Object { "$($_.active)" -ne '0' } |
                ForEach-Object storage)
        }

        $query = @{ content = 'backup' }
        if ($PSBoundParameters.ContainsKey('VMId')) { $query.vmid = $VMId }

        $backups = foreach ($storageName in $storages) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/nodes/$resolvedNode/storage/$storageName/content" -Query $query |
                ForEach-Object { ConvertTo-ProxmoxBackup -Content $_ -Node $resolvedNode -Connection $resolvedConnection }
        }

        # Newest first.
        $backups | Sort-Object CreationTime -Descending
    }
}