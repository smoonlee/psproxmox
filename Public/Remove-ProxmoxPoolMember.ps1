function Remove-ProxmoxPoolMember {
    <#
    .SYNOPSIS
    Removes VMs, containers, or storage from a Proxmox resource pool.

    .DESCRIPTION
    Removes guests and storage from a pool. The guests and storage themselves are not affected. Guests piped in are collected and removed with a single request.

    .PARAMETER Name
    Name of the pool.

    .PARAMETER VMId
    IDs of the VMs or containers to remove. Accepted from the pipeline by property name.

    .PARAMETER Storage
    IDs of storage to remove.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER PassThru
    Return the updated pool.

    .EXAMPLE
    Remove-ProxmoxPoolMember -Name web -VMId 101

    Takes VM 101 out of the web pool.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory, Position = 0)]
        [ValidateNotNullOrEmpty()]
        [string] $Name,

        [Parameter(ValueFromPipelineByPropertyName)]
        [int[]] $VMId,

        [string[]] $Storage,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [switch] $PassThru
    )

    begin {
        # Guests are collected so the pool is updated with one request per connection.
        $batches = [ordered]@{}
    }

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        if (-not $batches.Contains($resolvedConnection.Id)) {
            $batches[$resolvedConnection.Id] = [pscustomobject]@{
                Connection = $resolvedConnection
                VMIds = [System.Collections.Generic.List[int]]::new()
            }
        }
        foreach ($id in $VMId) {
            if (-not $batches[$resolvedConnection.Id].VMIds.Contains($id)) {
                $batches[$resolvedConnection.Id].VMIds.Add($id)
            }
        }
    }

    end {
        $storages = @($Storage | Where-Object { $_ } | Select-Object -Unique)
        foreach ($batch in $batches.Values) {
            $vmIds = @($batch.VMIds)
            if ($vmIds.Count -eq 0 -and $storages.Count -eq 0) {
                throw 'Specify at least one guest with -VMId or one storage with -Storage.'
            }

            $body = @{ poolid = $Name }
            if ($vmIds.Count) { $body.vms = $vmIds }
            if ($storages.Count) { $body.storage = $storages }
            $body.delete = $true

            $description = @()
            if ($vmIds.Count) { $description += "guests $($vmIds -join ', ')" }
            if ($storages.Count) { $description += "storage $($storages -join ', ')" }
            if ($PSCmdlet.ShouldProcess($Name, ('Remove {0} from Proxmox pool' -f ($description -join ' and ')))) {
                Invoke-ProxmoxApiRequest -Connection $batch.Connection -Method Put -Path '/pools' -Body $body | Out-Null
                if ($PassThru) {
                    Get-ProxmoxPool -Name ([WildcardPattern]::Escape($Name)) -Connection $batch.Connection
                }
            }
        }
    }
}
