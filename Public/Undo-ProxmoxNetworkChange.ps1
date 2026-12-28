function Undo-ProxmoxNetworkChange {
    <#
    .SYNOPSIS
    Discards pending network changes on a Proxmox node.

    .DESCRIPTION
    Discards all network changes on a node that have not been applied yet (the Revert button in the web UI). The running configuration is not touched.

    .PARAMETER Node
    Node to use. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Undo-ProxmoxNetworkChange -Node pve01

    Discards the pending network changes on pve01.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        if ($PSCmdlet.ShouldProcess($resolvedNode, 'Discard pending network changes')) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Delete -Path "/nodes/$resolvedNode/network" | Out-Null
        }
    }
}
