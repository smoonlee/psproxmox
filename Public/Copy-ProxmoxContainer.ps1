function Copy-ProxmoxContainer {
    <#
    .SYNOPSIS
    Clones a Proxmox LXC container.

    .DESCRIPTION
    Creates a new container as a copy of an existing container or container template, similar to exporting and importing a VM in Hyper-V. Clones of normal containers are always full copies. Clones of templates are linked clones, which share the template's volumes and are created quickly, unless -FullClone or -Storage is used. Returns an object with the new VMId, Name, Node, and task ID that can be piped to Get-ProxmoxContainer or Start-ProxmoxContainer.

    .PARAMETER VMId
    ID of the container or template to clone. Accepted from the pipeline by property name.

    .PARAMETER Node
    Proxmox node the container is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Name
    Host name of the new container.

    .PARAMETER NewVMId
    ID for the new container. Defaults to the next free ID in the cluster.

    .PARAMETER FullClone
    Make a full, independent copy of a template's volumes instead of a linked clone.

    .PARAMETER Storage
    Storage for the new container's volumes. Implies -FullClone, because Proxmox only accepts a storage for full clones.

    .PARAMETER DestinationNode
    Node to create the clone on. Only possible when the source volumes are on shared storage.

    .PARAMETER Description
    Notes for the new container. Alias: Notes.

    .PARAMETER Wait
    Wait for the Proxmox task to finish and return its final status, instead of returning the task ID (UPID) straight away.

    .PARAMETER TimeoutSeconds
    Maximum time to wait when -Wait is used. Defaults to 1800 seconds.

    .EXAMPLE
    Copy-ProxmoxContainer -VMId 9000 -Name web03 -Wait | Start-ProxmoxContainer

    Creates web03 as a linked clone of template 9000 and starts it.

    .EXAMPLE
    Copy-ProxmoxContainer -VMId 200 -Name ct01-test -Storage local-zfs -Wait

    Makes a full copy of container 200 on local-zfs.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] $Name,

        [ValidateRange(100, 999999999)]
        [int] $NewVMId,

        [switch] $FullClone,

        [string] $Storage,

        [string] $DestinationNode,

        [Alias('Notes')]
        [string] $Description,

        [switch] $Wait,

        [int] $TimeoutSeconds = 1800
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection

        $newId = if ($PSBoundParameters.ContainsKey('NewVMId')) { $NewVMId } else { Get-ProxmoxNextVMId -Connection $resolvedConnection }
        if ($PSBoundParameters.ContainsKey('NewVMId') -and -not (Test-ProxmoxVMIdAvailable -Connection $resolvedConnection -VMId $NewVMId)) {
            throw "VMId $NewVMId is already in use."
        }

        # Proxmox makes full clones of normal containers and linked clones of templates unless 'full' says otherwise.
        # Proxmox only accepts a target storage for full clones, so -Storage implies one.
        $body = @{ newid = $newId; hostname = $Name }
        if ($FullClone -or $Storage) { $body.full = $true }
        if ($Storage) { $body.storage = $Storage }
        if ($DestinationNode -and $DestinationNode -ne $resolvedNode) { $body.target = $DestinationNode }
        if ($Description) { $body.description = $Description }

        $finalNode = if ($body.ContainsKey('target')) { $DestinationNode } else { $resolvedNode }
        if ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId", "Clone container to $newId '$Name' on $finalNode")) {
            $upid = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path "/nodes/$resolvedNode/lxc/$VMId/clone" -Body $body
            $task = $null
            if ($Wait -and $upid) {
                $task = Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $resolvedNode -UPID $upid -TimeoutSeconds $TimeoutSeconds
            }

            $result = [pscustomobject][ordered]@{
                PSTypeName = 'PSProxmox.ContainerCreateResult'
                VMId = $newId
                Name = $Name
                Node = $finalNode
                SourceVMId = $VMId
                UPID = $upid
                Connection = $resolvedConnection.Id
            }
            if ($task) {
                $result | Add-Member -NotePropertyName Task -NotePropertyValue $task
            }
            $result
        }
    }
}
