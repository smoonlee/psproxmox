function Remove-ProxmoxContainerNetworkAdapter {
    <#
    .SYNOPSIS
    Removes a network adapter from a Proxmox LXC container.

    .DESCRIPTION
    Removes the network adapter in the slot given by -Index, similar to Hyper-V's Remove-VMNetworkAdapter.

    .PARAMETER VMId
    ID of the container. Accepted from the pipeline by property name, so objects from Get-ProxmoxContainer can be piped in.

    .PARAMETER Node
    Proxmox node the container is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Index
    Slot of the network adapter to remove, from 0 (net0) to 31 (net31). Accepted from the pipeline by property name.

    .EXAMPLE
    Remove-ProxmoxContainerNetworkAdapter -VMId 200 -Index 1

    Removes net1 from container 200.

    .EXAMPLE
    Get-ProxmoxContainerNetworkAdapter -VMId 200 | Where-Object Bridge -EQ vmbr9 | Remove-ProxmoxContainerNetworkAdapter

    Removes every network adapter of container 200 on bridge vmbr9.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(0, 31)]
        [int] $Index
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        $key = "net$Index"

        $config = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/nodes/$resolvedNode/lxc/$VMId/config"
        if (-not $config.PSObject.Properties[$key]) {
            throw "Container $VMId has no network adapter at $key."
        }

        if ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId/$key", "Remove container network adapter ($($config.$key))")) {
            Update-ProxmoxContainerConfig -Connection $resolvedConnection -Node $resolvedNode -VMId $VMId -Body @{ delete = $key } -Confirm:$false
        }
    }
}
