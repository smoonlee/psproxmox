function Get-ProxmoxContainer {
    <#
    .SYNOPSIS
    Gets Proxmox LXC containers.

    .DESCRIPTION
    Gets LXC containers in the cluster, by name or ID. Each container object includes its state, CPU, memory and swap, root disk, network adapters, and IP addresses, which running containers report without a guest agent.

    .PARAMETER Name
    Host names of the containers to get. Supports wildcards. An exact name that matches no container writes an error.

    .PARAMETER VMId
    IDs of the containers to get. Accepted from the pipeline by property name.

    .PARAMETER Node
    Only get containers on this node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Get-ProxmoxContainer

    Lists all containers.

    .EXAMPLE
    Get-ProxmoxContainer db*

    Gets the containers whose host names start with db.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(DefaultParameterSetName = 'Name')]
    [OutputType('PSProxmox.Container')]
    param(
        [Parameter(ParameterSetName = 'Name', Position = 0)]
        [SupportsWildcards()]
        [ValidateNotNullOrEmpty()]
        [string[]] $Name,

        [Parameter(ParameterSetName = 'Id', Mandatory, ValueFromPipelineByPropertyName)]
        [int[]] $VMId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resources = @(@(Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path '/cluster/resources' -Query @{ type = 'vm' }) |
            Where-Object type -EQ 'lxc')
        if ($Node) {
            $resources = @($resources | Where-Object node -EQ $Node)
        }

        $candidates = [System.Collections.Generic.List[object]]::new()
        if ($PSCmdlet.ParameterSetName -eq 'Id') {
            foreach ($id in $VMId) {
                $match = @($resources | Where-Object { [int] $_.vmid -eq $id })
                if ($match.Count) {
                    $candidates.AddRange([object[]] $match)
                }
                else {
                    Write-Error -Message "No container with VMId $id was found." -Category ObjectNotFound -TargetObject $id -ErrorId 'ContainerNotFound'
                }
            }
        }
        else {
            $candidates.AddRange([object[]] $resources)
        }

        $matchedPatterns = [System.Collections.Generic.HashSet[string]]::new()
        $seen = [System.Collections.Generic.HashSet[int]]::new()
        foreach ($resource in $candidates) {
            if (-not $seen.Add([int] $resource.vmid)) {
                continue
            }

            $containerPath = "/nodes/$($resource.node)/lxc/$($resource.vmid)"
            try {
                $config = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "$containerPath/config"
                $status = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "$containerPath/status/current"
            }
            catch {
                Write-Error -Message "Unable to read container $($resource.vmid): $($_.Exception.Message)" -TargetObject $resource.vmid -ErrorId 'ContainerUnavailable'
                continue
            }

            $interfaces = $null
            if ($status.status -eq 'running') {
                try {
                    $interfaces = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "$containerPath/interfaces"
                }
                catch {
                    Write-Verbose "No network information for container $($resource.vmid): $($_.Exception.Message)"
                }
            }

            $container = ConvertTo-ProxmoxContainer -Resource $resource -Configuration $config -Status $status -Interfaces $interfaces -Connection $resolvedConnection

            if ($Name) {
                $matching = @($Name | Where-Object { $container.Name -like $_ })
                if (-not $matching.Count) {
                    continue
                }
                foreach ($pattern in $matching) {
                    [void] $matchedPatterns.Add($pattern)
                }
            }

            $container
        }

        foreach ($pattern in $Name) {
            if (-not $matchedPatterns.Contains($pattern) -and -not [WildcardPattern]::ContainsWildcardCharacters($pattern)) {
                Write-Error -Message "No container named '$pattern' was found." -Category ObjectNotFound -TargetObject $pattern -ErrorId 'ContainerNotFound'
            }
        }
    }
}