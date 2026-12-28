function Get-ProxmoxPool {
    <#
    .SYNOPSIS
    Gets Proxmox resource pools.

    .DESCRIPTION
    Lists resource pools and their members. A pool groups VMs, containers, and storage so you can grant permissions on all of them at once, for example per team or project. Each pool lists its members (type vm, lxc, or storage, with VM ID, name, node, and storage), plus the VM IDs and storage IDs it contains. Hyper-V has no direct equivalent; pools are closest to SCVMM host groups or clouds used for delegation.

    .PARAMETER Name
    Name of the pool. Wildcards are supported. Defaults to all pools.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Get-ProxmoxPool

    Lists every pool you can see.

    .EXAMPLE
    (Get-ProxmoxPool -Name prod).VMIds | ForEach-Object { Get-ProxmoxVM -VMId $_ }

    Gets the VMs in the prod pool. Containers in the pool are returned by Get-ProxmoxContainer instead.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    [OutputType('PSProxmox.Pool')]
    param(
        [Parameter(Position = 0)]
        [SupportsWildcards()]
        [string] $Name = '*',

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection

        $pools = @(Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path '/pools' |
                Where-Object { $_.poolid -like $Name } |
                Sort-Object poolid)

        foreach ($pool in $pools) {
            # The pool list doesn't include members; reading a single pool does.
            $detail = $pool
            if ($null -eq $pool.PSObject.Properties['members']) {
                $detail = @(Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path '/pools' -Query @{ poolid = $pool.poolid }) |
                    Where-Object { $_.poolid -eq $pool.poolid } |
                    Select-Object -First 1
                if (-not $detail) { $detail = $pool }
            }
            ConvertTo-ProxmoxPool -Pool $detail -Connection $resolvedConnection
        }
    }
}
