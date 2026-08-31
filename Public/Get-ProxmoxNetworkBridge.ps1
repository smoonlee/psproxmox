function Get-ProxmoxNetworkBridge {
    [CmdletBinding()]
    param(
        [string] $Node,

        [object] $Connection,

        [string] $Name
    )

    $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
    $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
    $network = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/nodes/$resolvedNode/network" -Query @{ type = 'bridge' }

    if ($Name) {
        $network | Where-Object iface -EQ $Name
    }
    else {
        $network
    }
}
