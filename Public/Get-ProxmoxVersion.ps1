function Get-ProxmoxVersion {
    <#
    .SYNOPSIS
    Gets the Proxmox VE version.

    .DESCRIPTION
    Returns the Proxmox VE version (the pve-manager package version), release, and repository ID of the connected server, or of each node given with -Node, for example to check that all cluster nodes run the same version.

    .PARAMETER Node
    Nodes to get the version of. Without it, the connected server answers. Accepted from the pipeline by property name, so objects from Get-ProxmoxNode can be piped in.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Get-ProxmoxVersion

    Shows the version of the connected server.

    .EXAMPLE
    Get-ProxmoxNode | Get-ProxmoxVersion

    Shows the version of every node.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    [OutputType('PSProxmox.Version')]
    param(
        [Parameter(ValueFromPipelineByPropertyName)]
        [string[]] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection

        $targets = [System.Collections.Generic.List[string]]::new()
        foreach ($name in $Node) {
            if ($name) { $targets.Add($name) }
        }
        # An empty target asks the connected server through the cluster-wide /version endpoint.
        if ($targets.Count -eq 0) { $targets.Add('') }

        foreach ($target in $targets) {
            $path = if ($target) { "/nodes/$target/version" } else { '/version' }
            $version = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path $path
            [pscustomobject][ordered]@{
                PSTypeName = 'PSProxmox.Version'
                Node = if ($target) { $target } else { $null }
                Version = $version.version
                Release = $version.release
                RepositoryId = $version.repoid
                Connection = $resolvedConnection.Id
            }
        }
    }
}
