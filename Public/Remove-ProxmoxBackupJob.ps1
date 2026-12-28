function Remove-ProxmoxBackupJob {
    <#
    .SYNOPSIS
    Deletes a scheduled Proxmox backup job.

    .DESCRIPTION
    Deletes a backup job. Backups it already made are kept. Asks for confirmation unless -Confirm:$false is used.

    .PARAMETER Id
    ID of the job. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or its name. Defaults to the default connection. Accepted from the pipeline by property name.

    .EXAMPLE
    Remove-ProxmoxBackupJob backup-1a2b3c4d

    Deletes the job after confirmation.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipelineByPropertyName)]
        [string] $Id,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        if ($PSCmdlet.ShouldProcess($Id, 'Remove backup job; existing backups are kept')) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Delete -Path "/cluster/backup/$([uri]::EscapeDataString($Id))" | Out-Null
        }
    }
}