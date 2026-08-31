function Test-ProxmoxVMIdAvailable {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object] $Connection,

        [Parameter(Mandatory)]
        [int] $VMId
    )

    $resources = Invoke-ProxmoxApiRequest -Connection $Connection -Method Get -Path '/cluster/resources' -Query @{ type = 'vm' }
    -not (@($resources) | Where-Object { [int]$_.vmid -eq $VMId } | Select-Object -First 1)
}
