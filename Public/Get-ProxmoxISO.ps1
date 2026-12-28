function Get-ProxmoxISO {
    <#
    .SYNOPSIS
    Lists ISO images on Proxmox storage.

    .DESCRIPTION
    Lists ISO images on a storage of a node. Use the volid property with New-ProxmoxVM -Iso or Set-ProxmoxVMDvdDrive -Path.

    .PARAMETER Node
    Node to list ISO images on. Defaults to the connection's default node.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Storage
    Storage to list. Defaults to local.

    .PARAMETER Name
    Part of the ISO file name to match.

    .EXAMPLE
    Get-ProxmoxISO -Storage local -Name virtio

    Finds the VirtIO drivers ISO on the local storage.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    param(
        [string] $Node,

        [object] $Connection,

        [string] $Storage = 'local',

        [string] $Name
    )

    $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
    $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
    $content = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/nodes/$resolvedNode/storage/$Storage/content" -Query @{ content = 'iso' }

    if ($Name) {
        $content | Where-Object { $_.volid -like "*$Name*" -or $_.name -like "*$Name*" }
    }
    else {
        $content
    }
}
