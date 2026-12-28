function Connect-ProxmoxVM {
    <#
    .SYNOPSIS
    Opens the console of a Proxmox virtual machine in the browser.

    .DESCRIPTION
    Opens the VM's console in your default browser, like Hyper-V's Virtual Machine Connection. The page is the same one the Proxmox web UI opens, so the browser needs to be signed in to the web UI; API tokens don't sign the browser in. Use -WhatIf -PassThru to get the URL without opening it.

    .PARAMETER VMId
    ID of the virtual machine. Accepted from the pipeline by property name, so objects from Get-ProxmoxVM and similar commands can be piped in.

    .PARAMETER Node
    Proxmox node the VM is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Name
    Name shown in the console window title. Accepted from the pipeline by property name.

    .PARAMETER Viewer
    Console viewer: NoVnc (default), or XtermJs for VMs with a serial console.

    .PARAMETER PassThru
    Return the console URL.

    .EXAMPLE
    Get-ProxmoxVM web01 | Connect-ProxmoxVM

    Opens the console of web01.

    .EXAMPLE
    Connect-ProxmoxVM -VMId 101 -PassThru -WhatIf

    Shows the console URL of VM 101 without opening it.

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

        [ValidateSet('NoVnc', 'XtermJs')]
        [string] $Viewer = 'NoVnc',

        [switch] $PassThru
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        $url = Get-ProxmoxConsoleUrl -Connection $resolvedConnection -Node $resolvedNode -VMId $VMId -Name $Name -GuestType kvm -Viewer $Viewer

        if ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId", "Open console in the browser ($url)")) {
            Start-Process -FilePath $url
        }
        if ($PassThru) {
            $url
        }
    }
}