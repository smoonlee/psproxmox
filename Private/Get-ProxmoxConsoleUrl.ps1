function Get-ProxmoxConsoleUrl {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [object] $Connection,

        [Parameter(Mandatory)]
        [string] $Node,

        [Parameter(Mandatory)]
        [int] $VMId,

        [string] $Name,

        [Parameter(Mandatory)]
        [ValidateSet('kvm', 'lxc')]
        [string] $GuestType,

        [Parameter(Mandatory)]
        [ValidateSet('NoVnc', 'XtermJs')]
        [string] $Viewer
    )

    # The same console page the Proxmox web UI opens; the browser uses its own web UI login.
    $query = [ordered]@{
        console = $GuestType
        vmid = $VMId
        vmname = $Name
        node = $Node
        resize = 'off'
        cmd = ''
    }
    if ($Viewer -eq 'NoVnc') { $query.novnc = 1 } else { $query.xtermjs = 1 }

    $parts = foreach ($key in $query.Keys) {
        '{0}={1}' -f $key, [uri]::EscapeDataString([string] $query[$key])
    }
    "https://$($Connection.Server):$($Connection.Port)/?$($parts -join '&')"
}