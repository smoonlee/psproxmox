function Restart-ProxmoxNode {
    <#
    .SYNOPSIS
    Restarts a Proxmox node.

    .DESCRIPTION
    Reboots a Proxmox host, similar to Restart-Computer on a Hyper-V host. While the node shuts down, Proxmox shuts down or stops its running guests; guests set to start at boot start again afterwards. In a cluster, migrate guests away first if they must keep running. -Node is required so a node is never restarted by default. Asks for confirmation unless -Confirm:$false is used.

    .PARAMETER Node
    Node to restart. Required. Accepted from the pipeline by property name, so objects from Get-ProxmoxNode can be piped in.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Restart-ProxmoxNode -Node pve02

    Restarts pve02 after confirmation.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateNotNullOrEmpty()]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        if ($PSCmdlet.ShouldProcess($Node, 'Restart Proxmox node (running guests are shut down or stopped)')) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path "/nodes/$Node/status" -Body @{ command = 'reboot' } | Out-Null
        }
    }
}
