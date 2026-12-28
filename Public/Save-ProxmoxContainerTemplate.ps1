function Save-ProxmoxContainerTemplate {
    <#
    .SYNOPSIS
    Downloads an LXC container template from the Proxmox catalog.

    .DESCRIPTION
    Downloads a template from the catalog listed by Get-ProxmoxContainerTemplate -Available onto a storage. Requires the Datastore.AllocateTemplate privilege on the storage.

    .PARAMETER Name
    File name of the catalog template. Accepted from the pipeline by property name.

    .PARAMETER Storage
    Storage to save to. Defaults to local.

    .PARAMETER Node
    Node that downloads the template. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER PassThru
    Wait for the download and return the template.

    .PARAMETER Wait
    Wait for the download to finish and return its status.

    .PARAMETER TimeoutSeconds
    Maximum time to wait. Defaults to 1800 seconds.

    .EXAMPLE
    Get-ProxmoxContainerTemplate -Available -Name 'debian-12-standard*' | Save-ProxmoxContainerTemplate -PassThru

    Downloads the standard Debian 12 template to the local storage.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('PSProxmox.ContainerTemplate')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [string] $Name,

        [string] $Storage = 'local',

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [switch] $PassThru,

        [switch] $Wait,

        [int] $TimeoutSeconds = 1800
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection

        if ($PSCmdlet.ShouldProcess("$resolvedNode/$Storage", "Download container template $Name")) {
            $upid = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path "/nodes/$resolvedNode/aplinfo" -Body @{ storage = $Storage; template = $Name }
            $task = $null
            if ($upid -and ($Wait -or $PassThru)) {
                $task = Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $resolvedNode -UPID $upid -TimeoutSeconds $TimeoutSeconds
            }

            if ($PassThru) {
                Get-ProxmoxContainerTemplate -Storage $Storage -Node $resolvedNode -Connection $resolvedConnection | Where-Object Name -EQ $Name
            }
            elseif ($Wait) {
                $task
            }
            else {
                $upid
            }
        }
    }
}