function Get-ProxmoxContainerTemplate {
    <#
    .SYNOPSIS
    Lists LXC container templates.

    .DESCRIPTION
    Lists container templates already downloaded to a node's storage, or with -Available, the catalog of templates Proxmox can download. Use the VolumeId of a downloaded template with New-ProxmoxContainer -Template, and the Name of a catalog template with Save-ProxmoxContainerTemplate.

    .PARAMETER Name
    Template file name to match. Supports wildcards.

    .PARAMETER Storage
    Storage to list. Defaults to all active storage on the node that holds templates.

    .PARAMETER Available
    List the downloadable catalog instead of downloaded templates.

    .PARAMETER Node
    Node to list templates on. Defaults to the connection's default node.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Get-ProxmoxContainerTemplate

    Lists downloaded templates.

    .EXAMPLE
    Get-ProxmoxContainerTemplate -Available -Name 'debian-12-standard*'

    Finds the standard Debian 12 template in the catalog.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(DefaultParameterSetName = 'Downloaded')]
    [OutputType('PSProxmox.ContainerTemplate')]
    param(
        [SupportsWildcards()]
        [string] $Name,

        [Parameter(ParameterSetName = 'Downloaded')]
        [string] $Storage,

        [Parameter(ParameterSetName = 'Available', Mandatory)]
        [switch] $Available,

        [string] $Node,

        [object] $Connection
    )

    $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
    $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection

    if ($Available) {
        # The appliance catalog Proxmox can download from.
        $templates = foreach ($entry in @(Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/nodes/$resolvedNode/aplinfo")) {
            [pscustomobject][ordered]@{
                PSTypeName = 'PSProxmox.ContainerTemplate'
                Name = $entry.template
                OperatingSystem = $entry.os
                Version = $entry.version
                Section = $entry.section
                Description = $entry.headline
                VolumeId = $null
                Storage = $null
                SizeBytes = $null
                Node = $resolvedNode
                Connection = $resolvedConnection.Id
            }
        }
    }
    else {
        $storages = if ($Storage) {
            @($Storage)
        }
        else {
            @(Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/nodes/$resolvedNode/storage" -Query @{ content = 'vztmpl' } |
                Where-Object { "$($_.active)" -ne '0' } |
                ForEach-Object storage)
        }

        $templates = foreach ($storageName in $storages) {
            foreach ($entry in @(Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/nodes/$resolvedNode/storage/$storageName/content" -Query @{ content = 'vztmpl' })) {
                [pscustomobject][ordered]@{
                    PSTypeName = 'PSProxmox.ContainerTemplate'
                    Name = ($entry.volid -split '/')[-1]
                    OperatingSystem = $null
                    Version = $null
                    Section = $null
                    Description = $null
                    VolumeId = $entry.volid
                    Storage = $storageName
                    SizeBytes = [long] $entry.size
                    Node = $resolvedNode
                    Connection = $resolvedConnection.Id
                }
            }
        }
    }

    $templates | Where-Object { -not $Name -or $_.Name -like $Name } | Sort-Object Name
}