function Stop-ProxmoxNode {
    <#
    .SYNOPSIS
    Shuts down a Proxmox node.

    .DESCRIPTION
    Shuts down a Proxmox host, similar to Stop-Computer on a Hyper-V host. Running guests are shut down or stopped. The node can't be powered on again through the API; use its power button, IPMI/iDRAC/iLO, or Wake-on-LAN. -Node is required so a node is never shut down by default. Asks for confirmation unless -Confirm:$false is used.

    .PARAMETER Node
    Node to shut down. Required. Accepted from the pipeline by property name, so objects from Get-ProxmoxNode can be piped in.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Stop-ProxmoxNode -Node pve03

    Shuts down pve03 after confirmation.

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
        if ($PSCmdlet.ShouldProcess($Node, 'Shut down Proxmox node (it must be powered on again locally or out of band)')) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path "/nodes/$Node/status" -Body @{ command = 'shutdown' } | Out-Null
        }
    }
}
