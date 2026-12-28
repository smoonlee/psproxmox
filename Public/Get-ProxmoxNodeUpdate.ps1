function Get-ProxmoxNodeUpdate {
    <#
    .SYNOPSIS
    Lists the package updates available for a Proxmox node.

    .DESCRIPTION
    Lists Debian and Proxmox packages that can be upgraded on a node, with the installed and new versions, similar to checking Windows Update on a Hyper-V host. The list comes from the package lists Proxmox last downloaded (it refreshes them daily); use -Refresh to download them again first. This command doesn't install updates.

    .PARAMETER Node
    Node to use. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Refresh
    Refresh the package lists first (apt-get update) and wait for that to finish. Needs the Sys.Modify privilege.

    .PARAMETER TimeoutSeconds
    Maximum time to wait for the refresh. Defaults to 600 seconds.

    .EXAMPLE
    Get-ProxmoxNodeUpdate -Refresh

    Refreshes the package lists on the default node and lists the available updates.

    .EXAMPLE
    Get-ProxmoxNode | Get-ProxmoxNodeUpdate | Group-Object Node

    Counts the available updates per node.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    [OutputType('PSProxmox.NodeUpdate')]
    param(
        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [switch] $Refresh,

        [int] $TimeoutSeconds = 600
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection

        if ($Refresh) {
            Write-Verbose "Refreshing the package lists on $resolvedNode (apt-get update)."
            $upid = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path "/nodes/$resolvedNode/apt/update"
            if ($upid) {
                Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $resolvedNode -UPID $upid -TimeoutSeconds $TimeoutSeconds | Out-Null
            }
        }

        $packages = @(Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/nodes/$resolvedNode/apt/update")
        foreach ($package in $packages | Where-Object { $_ -and $_.Package } | Sort-Object Package) {
            [pscustomobject][ordered]@{
                PSTypeName = 'PSProxmox.NodeUpdate'
                Package = $package.Package
                CurrentVersion = $package.OldVersion
                NewVersion = $package.Version
                Priority = $package.Priority
                Section = $package.Section
                Origin = $package.Origin
                Title = $package.Title
                Description = $package.Description
                Node = $resolvedNode
                Connection = $resolvedConnection.Id
            }
        }
    }
}
