function Stop-ProxmoxVM {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [string] $Node,

        [object] $Connection,

        [switch] $Shutdown,

        [switch] $Wait,

        [int] $TimeoutSeconds = 600
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        $action = if ($Shutdown) { 'shutdown' } else { 'stop' }
        if ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId", "Stop Proxmox VM using $action")) {
            $upid = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path "/nodes/$resolvedNode/qemu/$VMId/status/$action"
            if ($Wait) {
                Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $resolvedNode -UPID $upid -TimeoutSeconds $TimeoutSeconds
            }
            else {
                $upid
            }
        }
    }
}
