function Submit-ProxmoxSdnChange {
    <#
    .SYNOPSIS
    Applies pending Proxmox SDN changes.

    .DESCRIPTION
    Applies all pending SDN zone, VNet, and subnet changes to every node in the cluster, like the Apply button on the SDN page of the web UI. New VNets then appear as bridges guests can use; deleted ones are removed. Returns the UPID of the task unless -Wait is used.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Wait
    Wait for the task to finish and return its final status.

    .PARAMETER TimeoutSeconds
    Maximum time to wait. Defaults to 600 seconds.

    .EXAMPLE
    Submit-ProxmoxSdnChange -Wait

    Applies pending SDN changes and waits until every node has reloaded its network.

    .EXAMPLE
    Submit-ProxmoxSdnChange -WhatIf

    Shows what would happen without applying anything.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [switch] $Wait,

        [int] $TimeoutSeconds = 600
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        if ($PSCmdlet.ShouldProcess($resolvedConnection.Id, 'Apply pending SDN configuration to all cluster nodes')) {
            $upid = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Put -Path '/cluster/sdn'
            if ($Wait -and "$upid" -like 'UPID:*') {
                $taskNode = Resolve-ProxmoxTaskNode -UPID $upid -Connection $resolvedConnection
                Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $taskNode -UPID $upid -TimeoutSeconds $TimeoutSeconds
            }
            else {
                $upid
            }
        }
    }
}
