function Update-ProxmoxContainerConfig {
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

    # Unlike QEMU, Proxmox only offers PUT for container configuration, and it applies the change before
    # returning. Wait anyway if a future version returns a task ID.
    if ($PSCmdlet.ShouldProcess("$Node/$VMId", 'Update container configuration')) {
        $result = Invoke-ProxmoxApiRequest -Connection $Connection -Method Put -Path "/nodes/$Node/lxc/$VMId/config" -Body $Body
        if ($result -like 'UPID:*') {
            Wait-ProxmoxTaskInternal -Connection $Connection -Node $Node -UPID $result -TimeoutSeconds $TimeoutSeconds | Out-Null
        }
    }
}
