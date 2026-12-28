function Remove-ProxmoxStorage {
    <#
    .SYNOPSIS
    Removes a storage definition from Proxmox.

    .DESCRIPTION
    Removes a storage from the cluster-wide storage configuration. This only removes the definition: the data on the storage (disk images, backups, ISO images) is not deleted, and the share, volume group, or pool stays as it is. VMs and containers that still reference volumes on the storage will fail to start. Asks for confirmation unless -Confirm:$false is used.

    .PARAMETER Name
    ID of the storage. Accepted from the pipeline by property name (also as Storage).

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Remove-ProxmoxStorage -Name old-nas

    Removes the old-nas storage definition after confirmation; its files stay on the NAS.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [Alias('Storage')]
        [string] $Name,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        if ($PSCmdlet.ShouldProcess($Name, 'Remove storage definition (the data on the storage is not deleted)')) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Delete -Path "/storage/$([uri]::EscapeDataString($Name))" | Out-Null
        }
    }
}
