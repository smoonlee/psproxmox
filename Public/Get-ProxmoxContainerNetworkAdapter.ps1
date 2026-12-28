function Get-ProxmoxContainerNetworkAdapter {
    <#
    .SYNOPSIS
    Gets the network adapters of a Proxmox LXC container.

    .DESCRIPTION
    Returns one object per network adapter (net0, net1, ...) with its interface name, MAC address, bridge, VLAN, IPv4 and IPv6 settings, firewall, MTU, and rate limit, similar to Hyper-V's Get-VMNetworkAdapter. The objects can be piped to Set-ProxmoxContainerNetworkAdapter and Remove-ProxmoxContainerNetworkAdapter.

    .PARAMETER VMId
    ID of the container. Accepted from the pipeline by property name, so objects from Get-ProxmoxContainer can be piped in.

    .PARAMETER Node
    Proxmox node the container is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Get-ProxmoxContainerNetworkAdapter -VMId 200

    Lists the network adapters of container 200.

    .EXAMPLE
    Get-ProxmoxContainer | Get-ProxmoxContainerNetworkAdapter | Where-Object VlanId -EQ 20

    Finds container network adapters on VLAN 20.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    [OutputType('PSProxmox.ContainerNetworkAdapter')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        $config = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/nodes/$resolvedNode/lxc/$VMId/config"

        $config.PSObject.Properties |
            Where-Object Name -Match '^net\d+$' |
            Sort-Object { [int] ($_.Name -replace '^net', '') } |
            ForEach-Object {
                ConvertFrom-ProxmoxContainerNetworkAdapter -Name $_.Name -Value $_.Value -VMId $VMId -Node $resolvedNode -Connection $resolvedConnection
            }
    }
}
