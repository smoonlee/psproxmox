function Remove-ProxmoxUser {
    <#
    .SYNOPSIS
    Deletes a Proxmox user.

    .DESCRIPTION
    Deletes a user and its API tokens. Asks for confirmation unless -Confirm:$false is used.

    .PARAMETER UserId
    User ID including the realm. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or its name. Defaults to the default connection. Accepted from the pipeline by property name.

    .EXAMPLE
    Remove-ProxmoxUser automation@pve

    Deletes the automation@pve user after confirmation.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipelineByPropertyName)]
        [string] $UserId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        if ($PSCmdlet.ShouldProcess($UserId, 'Remove Proxmox user and its API tokens')) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Delete -Path "/access/users/$([uri]::EscapeDataString($UserId))" | Out-Null
        }
    }
}