function ConvertTo-ProxmoxContainerTemplate {
    <#
    .SYNOPSIS
    Converts a Proxmox LXC container into a template.

    .DESCRIPTION
    Turns a stopped container into a template that Copy-ProxmoxContainer can clone quickly with linked clones. This cannot be undone. Asks for confirmation unless -Confirm:$false is used.

    .PARAMETER VMId
    ID of the container. Accepted from the pipeline by property name, so objects from Get-ProxmoxContainer can be piped in.

    .PARAMETER Node
    Proxmox node the container is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Wait
    Wait for the Proxmox task to finish and return its final status, instead of returning the task ID (UPID) straight away.

    .PARAMETER TimeoutSeconds
    Maximum time to wait when -Wait is used. Defaults to 600 seconds.

    .EXAMPLE
    ConvertTo-ProxmoxContainerTemplate -VMId 9000

    Converts container 9000 into a template.

    .EXAMPLE
    Stop-ProxmoxContainer -VMId 9000 -Shutdown -Wait; ConvertTo-ProxmoxContainerTemplate -VMId 9000 -Confirm:$false

    Shuts container 9000 down and converts it without asking.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [switch] $Wait,

        [int] $TimeoutSeconds = 600
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        if ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId", 'Convert container to a template. This cannot be undone')) {
            $upid = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path "/nodes/$resolvedNode/lxc/$VMId/template"
            if ($Wait -and $upid -like 'UPID:*') {
                Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $resolvedNode -UPID $upid -TimeoutSeconds $TimeoutSeconds
            }
            else {
                $upid
            }
        }
    }
}
