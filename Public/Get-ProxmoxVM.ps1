function Get-ProxmoxVM {
    <#
    .SYNOPSIS
    Gets Proxmox virtual machines.

    .DESCRIPTION
    Gets QEMU virtual machines in the cluster, by name or ID, similar to Hyper-V's Get-VM. Each VM object includes its state, CPU and memory settings and usage, notes, network adapters with IP addresses from the QEMU guest agent, disks, DVD drives, and the raw Proxmox configuration. Details are read from each VM directly, so they are accurate immediately after a change.

    .PARAMETER Name
    Names of the VMs to get. Supports wildcards. An exact name that matches no VM writes an error.

    .PARAMETER VMId
    IDs of the VMs to get. Accepted from the pipeline by property name.

    .PARAMETER Node
    Only get VMs on this node. Unlike most commands, this does not default to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Get-ProxmoxVM

    Lists all VMs.

    .EXAMPLE
    Get-ProxmoxVM web*

    Gets the VMs whose names start with web.

    .EXAMPLE
    Get-ProxmoxVM -VMId 101 | Format-List *

    Shows every property of VM 101.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(DefaultParameterSetName = 'Name')]
    [OutputType('PSProxmox.VM')]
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

        # /cluster/resources lists every VM and its node immediately, but its other fields are a cache
        # refreshed every few seconds. Use it only to find VMs; read details from each VM directly.
        $resources = @(@(Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path '/cluster/resources' -Query @{ type = 'vm' }) |
            Where-Object type -EQ 'qemu')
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
                    Write-Error -Message "No virtual machine with VMId $id was found." -Category ObjectNotFound -TargetObject $id -ErrorId 'VMNotFound'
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

            $vmPath = "/nodes/$($resource.node)/qemu/$($resource.vmid)"
            try {
                $config = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "$vmPath/config"
                $status = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "$vmPath/status/current"
            }
            catch {
                Write-Error -Message "Unable to read VM $($resource.vmid): $($_.Exception.Message)" -TargetObject $resource.vmid -ErrorId 'VMUnavailable'
                continue
            }

            # IP addresses are only known through the QEMU guest agent inside a running VM.
            $guestInterfaces = $null
            if ($status.status -eq 'running' -and "$($config.agent)" -match '^(1|enabled=1)') {
                try {
                    $guestInterfaces = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "$vmPath/agent/network-get-interfaces"
                }
                catch {
                    Write-Verbose "No guest agent network information for VM $($resource.vmid): $($_.Exception.Message)"
                }
            }

            $vm = ConvertTo-ProxmoxVM -Resource $resource -Configuration $config -Status $status -GuestInterfaces $guestInterfaces -Connection $resolvedConnection

            if ($Name) {
                $matching = @($Name | Where-Object { $vm.Name -like $_ })
                if (-not $matching.Count) {
                    continue
                }
                foreach ($pattern in $matching) {
                    [void] $matchedPatterns.Add($pattern)
                }
            }

            $vm
        }

        foreach ($pattern in $Name) {
            if (-not $matchedPatterns.Contains($pattern) -and -not [WildcardPattern]::ContainsWildcardCharacters($pattern)) {
                Write-Error -Message "No virtual machine named '$pattern' was found." -Category ObjectNotFound -TargetObject $pattern -ErrorId 'VMNotFound'
            }
        }
    }
}
