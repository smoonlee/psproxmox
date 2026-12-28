function Remove-ProxmoxGroup {
    <#
    .SYNOPSIS
    Deletes a Proxmox group.

    .DESCRIPTION
    Deletes a group and the permissions granted to it. Its members are kept. Asks for confirmation unless -Confirm:$false is used.

    .PARAMETER Name
    Name of the group. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or its name. Defaults to the default connection. Accepted from the pipeline by property name.

    .EXAMPLE
    Remove-ProxmoxGroup helpdesk

    Deletes the helpdesk group after confirmation.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipelineByPropertyName)]
        [string] $Name,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        if ($PSCmdlet.ShouldProcess($Name, 'Remove Proxmox group and the permissions granted to it')) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Delete -Path "/access/groups/$([uri]::EscapeDataString($Name))" | Out-Null
        }
    }
}