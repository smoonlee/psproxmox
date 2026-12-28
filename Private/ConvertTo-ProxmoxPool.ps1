function ConvertTo-ProxmoxPool {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object] $Pool,

        [Parameter(Mandatory)]
        [object] $Connection
    )

    $members = @(foreach ($member in @($Pool.members | Where-Object { $_ })) {
            $type = switch ("$($member.type)") {
                'qemu' { 'vm' }
                'lxc' { 'lxc' }
                default { "$($member.type)" }
            }
            [pscustomobject][ordered]@{
                PSTypeName = 'PSProxmox.PoolMember'
                Type = $type
                VMId = if ($null -ne $member.vmid -and "$($member.vmid)" -ne '') { [int] $member.vmid } else { $null }
                Name = $member.name
                Node = $member.node
                Storage = $member.storage
                Id = $member.id
            }
        })

    [pscustomobject][ordered]@{
        PSTypeName = 'PSProxmox.Pool'
        Name = $Pool.poolid
        Comment = $Pool.comment
        Members = $members
        VMIds = [int[]] @($members | Where-Object { $null -ne $_.VMId } | ForEach-Object VMId)
        Storages = [string[]] @($members | Where-Object { $_.Type -eq 'storage' } | ForEach-Object Storage | Select-Object -Unique)
        Connection = $Connection.Id
    }
}
