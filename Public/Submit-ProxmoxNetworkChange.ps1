function Submit-ProxmoxNetworkChange {
    <#
    .SYNOPSIS
    Applies pending network changes on a Proxmox node.

    .DESCRIPTION
    Applies the pending network configuration of a node and reloads its networking (the Apply Configuration button in the web UI). A wrong change, for example to the bridge, address, or gateway used for management, can cut off access to the node, and you may need console access to fix it. Asks for confirmation unless -Confirm:$false is used. Returns the UPID of the reload task, or its final status with -Wait.

    .PARAMETER Node
    Node to use. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Wait
    Wait for the reload to finish and return its status.

    .PARAMETER TimeoutSeconds
    Maximum time to wait. Defaults to 600 seconds.

    .EXAMPLE
    Submit-ProxmoxNetworkChange -Node pve01 -Wait

    Applies the pending network changes on pve01 after confirmation and waits for the reload.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [switch] $Wait,

        [int] $TimeoutSeconds = 600
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection

        $description = "Apply the pending network changes on node $resolvedNode and reload its networking."
        $warning = "Applying the pending network changes on node $resolvedNode reloads its networking. A wrong change, for example to the bridge or address used for management, can cut off access to the node. Continue?"
        if ($PSCmdlet.ShouldProcess($description, $warning, 'Apply Proxmox network changes')) {
            $upid = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Put -Path "/nodes/$resolvedNode/network"
            if ($Wait -and $upid) {
                Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $resolvedNode -UPID $upid -TimeoutSeconds $TimeoutSeconds
            }
            else {
                $upid
            }
        }
    }
}
