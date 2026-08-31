function Get-ProxmoxVMNetworkAdapter {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [string] $Node,

        [object] $Connection
    )

    $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
    $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
    $config = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/nodes/$resolvedNode/qemu/$VMId/config"

    foreach ($property in $config.PSObject.Properties | Where-Object Name -Match '^net\d+$') {
        ConvertFrom-ProxmoxNetworkAdapter -Name $property.Name -Value $property.Value
    }
}
