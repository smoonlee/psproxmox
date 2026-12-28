function Update-ProxmoxVMConfig {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [object] $Connection,

        [Parameter(Mandatory)]
        [string] $Node,

        [Parameter(Mandatory)]
        [int] $VMId,

        [Parameter(Mandatory)]
        [hashtable] $Body,

        [int] $TimeoutSeconds = 600
    )

    # POST runs the change as a task. Unlike PUT, it doesn't time out at the Proxmox proxy (HTTP 596)
    # when allocating or deleting a disk takes longer than about 30 seconds.
    if ($PSCmdlet.ShouldProcess("$Node/$VMId", 'Update VM configuration')) {
        $upid = Invoke-ProxmoxApiRequest -Connection $Connection -Method Post -Path "/nodes/$Node/qemu/$VMId/config" -Body $Body
        if ($upid -like 'UPID:*') {
            Wait-ProxmoxTaskInternal -Connection $Connection -Node $Node -UPID $upid -TimeoutSeconds $TimeoutSeconds | Out-Null
        }
    }
}