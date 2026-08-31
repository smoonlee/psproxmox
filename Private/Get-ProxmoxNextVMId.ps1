function Get-ProxmoxNextVMId {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object] $Connection
    )

    try {
        $nextId = Invoke-ProxmoxApiRequest -Connection $Connection -Method Get -Path '/cluster/nextid'
        if ($nextId -and [int]$nextId -gt 0) {
            return [int]$nextId
        }
    }
    catch {
        Write-Verbose "Proxmox nextid endpoint failed, falling back to cluster resources: $($_.Exception.Message)"
    }

    $resources = Invoke-ProxmoxApiRequest -Connection $Connection -Method Get -Path '/cluster/resources' -Query @{ type = 'vm' }
    $highestId = 99
    foreach ($resource in @($resources)) {
        if ($resource.vmid -and [int]$resource.vmid -gt $highestId) {
            $highestId = [int]$resource.vmid
        }
    }

    $highestId + 1
}
