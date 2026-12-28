function Connect-ProxmoxContainer {
    <#
    .SYNOPSIS
    Opens the console of a Proxmox LXC container in the browser.

    .DESCRIPTION
    Opens the container's console in your default browser. The browser needs to be signed in to the Proxmox web UI. Use -WhatIf -PassThru to get the URL without opening it.

    .PARAMETER VMId
    ID of the container. Accepted from the pipeline by property name, so objects from Get-ProxmoxContainer can be piped in.

    .PARAMETER Node
    Proxmox node the container is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Name
    Name shown in the console window title. Accepted from the pipeline by property name.

    .PARAMETER Viewer
    Console viewer: XtermJs (default) or NoVnc.

    .PARAMETER PassThru
    Return the console URL.

    .EXAMPLE
    Connect-ProxmoxContainer -VMId 200

    Opens the console of container 200.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([string])]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Name,

        [ValidateSet('XtermJs', 'NoVnc')]
        [string] $Viewer = 'XtermJs',

        [switch] $PassThru
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        $url = Get-ProxmoxConsoleUrl -Connection $resolvedConnection -Node $resolvedNode -VMId $VMId -Name $Name -GuestType lxc -Viewer $Viewer

        if ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId", "Open console in the browser ($url)")) {
            Start-Process -FilePath $url
        }
        if ($PassThru) {
            $url
        }
    }
}