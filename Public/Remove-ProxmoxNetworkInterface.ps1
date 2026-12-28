function Remove-ProxmoxNetworkInterface {
    <#
    .SYNOPSIS
    Removes a network interface from a Proxmox node.

    .DESCRIPTION
    Removes a bridge, bond, VLAN, or other interface from the node's network configuration. Removing the interface used for management, or a bridge that guests use, can cut off access once applied. Asks for confirmation unless -Confirm:$false is used. The change is pending until you apply it with Submit-ProxmoxNetworkChange (or discard it with Undo-ProxmoxNetworkChange).

    .PARAMETER Name
    Name of the interface. Accepted from the pipeline by property name (also as iface).

    .PARAMETER Node
    Node to use. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Get-ProxmoxNetworkInterface -Name vmbr9 | Remove-ProxmoxNetworkInterface

    Removes vmbr9 after confirmation.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [Alias('Iface')]
        [string] $Name,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        if ($PSCmdlet.ShouldProcess("$resolvedNode/$Name", 'Remove network interface (pending until Submit-ProxmoxNetworkChange)')) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Delete -Path "/nodes/$resolvedNode/network/$([uri]::EscapeDataString($Name))" | Out-Null
        }
    }
}
