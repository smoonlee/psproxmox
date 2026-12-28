function Unlock-ProxmoxVM {
    <#
    .SYNOPSIS
    Removes a stuck lock from a Proxmox virtual machine.

    .DESCRIPTION
    Proxmox locks a VM while a backup, snapshot, migration, or similar task runs, and refuses most changes until the lock is gone. If such a task crashed, the lock can stay behind. This command removes it, like running qm unlock on the node. Check with Get-ProxmoxTask -Running first: removing the lock while a task still works on the VM can corrupt its configuration or disks. Proxmox only lets the root@pam user remove a lock (the skiplock option). It treats an API token as a separate user, so it normally refuses this even for root@pam's tokens; connect with root@pam's password instead. Does nothing when the VM isn't locked. Asks for confirmation if $ConfirmPreference is Medium or lower.

    .PARAMETER VMId
    ID of the virtual machine. Accepted from the pipeline by property name, so objects from Get-ProxmoxVM and similar commands can be piped in.

    .PARAMETER Node
    Proxmox node the VM is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    if (-not (Get-ProxmoxTask -VMId 101 -Running)) {
        Unlock-ProxmoxVM -VMId 101
    }

    Removes the lock from VM 101 if no task is still running for it.

    .EXAMPLE
    Get-ProxmoxVM | Where-Object Lock | Unlock-ProxmoxVM -Confirm

    Asks to unlock each locked VM.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        $configPath = "/nodes/$resolvedNode/qemu/$VMId/config"

        $config = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path $configPath
        if (-not $config.lock) {
            Write-Verbose "VM $VMId is not locked; nothing to do."
            return
        }

        if ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId", "Remove the '$($config.lock)' lock. Make sure no task is still working on the VM")) {
            # Proxmox refuses to change a locked VM unless 'skiplock' is set, which only root@pam may use.
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Put -Path $configPath -Body @{ delete = 'lock'; skiplock = $true } | Out-Null
        }
    }
}
