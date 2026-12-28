function Get-ProxmoxStorage {
    <#
    .SYNOPSIS
    Gets Proxmox storage.

    .DESCRIPTION
    With -Node, returns the storage available on that node, including usage. Without it, returns the cluster-wide storage configuration.

    .PARAMETER Node
    Node to list storage for. Unlike most commands, this does not default to the connection's default node.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Name
    Name of the storage to return.

    .PARAMETER Content
    Only return storage that can hold this content type, for example images, iso, rootdir, or backup. Applies with -Node.

    .EXAMPLE
    Get-ProxmoxStorage -Node pve01 -Content images

    Lists storage on pve01 that can hold VM disks.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    param(
        [string] $Node,

        [object] $Connection,

        [string] $Name,

        [string] $Content
    )

    $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
    $query = @{}
    if ($Content) { $query.content = $Content }

    if ($Node) {
        $storage = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/nodes/$Node/storage" -Query $query
    }
    else {
        $storage = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path '/storage'
    }

    if ($Name) {
        $storage | Where-Object { $_.storage -eq $Name -or $_.Name -eq $Name }
    }
    else {
        $storage
    }
}
