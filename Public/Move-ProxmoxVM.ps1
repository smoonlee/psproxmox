function Move-ProxmoxVM {
    <#
    .SYNOPSIS
    Migrates a Proxmox virtual machine to another node.

    .DESCRIPTION
    Moves a VM to another node in the cluster, similar to Hyper-V's Move-VM. Running VMs are live-migrated; stopped VMs are moved offline. VMs with disks on local storage need -IncludeStorage.

    .PARAMETER VMId
    ID of the virtual machine. Accepted from the pipeline by property name, so objects from Get-ProxmoxVM and similar commands can be piped in.

    .PARAMETER Node
    Node the VM is on now. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER DestinationNode
    Node to move the VM to. Alias: DestinationHost.

    .PARAMETER DestinationStorage
    Storage on the destination node for disks copied with -IncludeStorage.

    .PARAMETER IncludeStorage
    Copy disks on local storage to the destination node.

    .PARAMETER Wait
    Wait for the Proxmox task to finish and return its final status, instead of returning the task ID (UPID) straight away.

    .PARAMETER TimeoutSeconds
    Maximum time to wait when -Wait is used. Defaults to 3600 seconds.

    .EXAMPLE
    Move-ProxmoxVM -VMId 101 -DestinationNode pve02 -Wait

    Moves VM 101 to pve02.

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
        [Alias('DestinationHost')]
        [string] $DestinationNode,

        [string] $DestinationStorage,

        [switch] $IncludeStorage,

        [switch] $Wait,

        [int] $TimeoutSeconds = 3600
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        $vmPath = "/nodes/$resolvedNode/qemu/$VMId"

        if ($DestinationNode -eq $resolvedNode) {
            throw "VM $VMId is already on node '$resolvedNode'."
        }

        # Like Hyper-V, live-migrate running VMs and move stopped VMs offline.
        $status = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "$vmPath/status/current"
        $body = @{
            target = $DestinationNode
            online = $status.status -eq 'running'
        }
        if ($IncludeStorage) { $body['with-local-disks'] = $true }
        if ($DestinationStorage) { $body.targetstorage = $DestinationStorage }

        $mode = if ($body.online) { 'Live-migrate' } else { 'Migrate' }
        if ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId", "$mode VM to node '$DestinationNode'")) {
            $upid = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path "$vmPath/migrate" -Body $body
            if ($Wait -and $upid) {
                Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $resolvedNode -UPID $upid -TimeoutSeconds $TimeoutSeconds
            }
            else {
                $upid
            }
        }
    }
}
