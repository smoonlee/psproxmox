function Unlock-ProxmoxContainer {
    <#
    .SYNOPSIS
    Removes a stuck lock from a Proxmox LXC container.

    .DESCRIPTION
    Proxmox locks a container while a backup, snapshot, migration, or similar task runs. If such a task crashed, the lock can stay behind. This command asks Proxmox to remove it. Check with Get-ProxmoxTask -Running first: removing the lock while a task still works on the container can corrupt it. Current Proxmox versions don't allow removing a container lock through the API (there is no skiplock option for containers, unlike VMs), so the command explains how to run pct unlock as root on the node when Proxmox refuses. Does nothing when the container isn't locked.

    .PARAMETER VMId
    ID of the container. Accepted from the pipeline by property name, so objects from Get-ProxmoxContainer can be piped in.

    .PARAMETER Node
    Proxmox node the container is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Unlock-ProxmoxContainer -VMId 200

    Removes the lock from container 200, or explains how to do it with pct unlock.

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
        $configPath = "/nodes/$resolvedNode/lxc/$VMId/config"

        $config = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path $configPath
        if (-not $config.lock) {
            Write-Verbose "Container $VMId is not locked; nothing to do."
            return
        }

        if ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId", "Remove the '$($config.lock)' lock. Make sure no task is still working on the container")) {
            # The container API has no 'skiplock' option (sending it fails parameter validation), and current
            # Proxmox versions refuse any change to a locked container, so explain the 'pct unlock' alternative.
            try {
                Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Put -Path $configPath -Body @{ delete = 'lock' } | Out-Null
            }
            catch {
                throw "Proxmox refused to remove the '$($config.lock)' lock from container $VMId. The Proxmox API doesn't allow unlocking containers; run 'pct unlock $VMId' as root on node $resolvedNode instead. $($_.Exception.Message)"
            }
        }
    }
}
