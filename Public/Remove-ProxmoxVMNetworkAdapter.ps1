function Remove-ProxmoxVMNetworkAdapter {
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [string] $Node,

        [object] $Connection,

        [ValidateRange(0, 31)]
        [int] $Index = 0,

        [switch] $Wait,

        [int] $TimeoutSeconds = 600
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        $body = @{ delete = "net$Index" }
        if ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId/net$Index", 'Remove Proxmox VM network adapter')) {
            $upid = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Put -Path "/nodes/$resolvedNode/qemu/$VMId/config" -Body $body
            if ($Wait -and $upid) {
                Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $resolvedNode -UPID $upid -TimeoutSeconds $TimeoutSeconds
            }
            else {
                $upid
            }
        }
    }
}
