function Add-ProxmoxPoolMember {
    <#
    .SYNOPSIS
    Adds VMs, containers, or storage to a Proxmox resource pool.

    .DESCRIPTION
    Adds guests and storage to a pool. Guests piped in are collected and added with a single request. A guest can only be in one pool; use -AllowMove to move guests that are already in another pool.

    .PARAMETER Name
    Name of the pool.

    .PARAMETER VMId
    IDs of the VMs or containers to add. Accepted from the pipeline by property name, so objects from Get-ProxmoxVM and Get-ProxmoxContainer can be piped in.

    .PARAMETER Storage
    IDs of storage to add, for example local-zfs.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER AllowMove
    Move guests that are already in another pool into this one instead of failing.

    .PARAMETER PassThru
    Return the updated pool.

    .EXAMPLE
    Get-ProxmoxVM -Name web* | Add-ProxmoxPoolMember -Name web

    Adds every VM whose name starts with web to the web pool.

    .EXAMPLE
    Add-ProxmoxPoolMember -Name web -VMId 101, 102 -Storage local-zfs -AllowMove -PassThru

    Adds two guests, moving them from any other pool, and the local-zfs storage.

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

        [switch] $AllowMove,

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
            if ($AllowMove) { $body['allow-move'] = $true }

            $description = @()
            if ($vmIds.Count) { $description += "guests $($vmIds -join ', ')" }
            if ($storages.Count) { $description += "storage $($storages -join ', ')" }
            if ($PSCmdlet.ShouldProcess($Name, ('Add {0} to Proxmox pool' -f ($description -join ' and ')))) {
                Invoke-ProxmoxApiRequest -Connection $batch.Connection -Method Put -Path '/pools' -Body $body | Out-Null
                if ($PassThru) {
                    Get-ProxmoxPool -Name ([WildcardPattern]::Escape($Name)) -Connection $batch.Connection
                }
            }
        }
    }
}
