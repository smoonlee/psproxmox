function Remove-ProxmoxApiToken {
    <#
    .SYNOPSIS
    Deletes a Proxmox API token.

    .DESCRIPTION
    Deletes an API token, which stops it from working immediately. Asks for confirmation unless -Confirm:$false is used.

    .PARAMETER UserId
    User the token belongs to. Accepted from the pipeline by property name.

    .PARAMETER Name
    Name of the token, the part after the !. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or its name. Defaults to the default connection. Accepted from the pipeline by property name.

    .EXAMPLE
    Get-ProxmoxApiToken automation@pve | Where-Object Name -EQ deploy | Remove-ProxmoxApiToken

    Deletes the automation@pve!deploy token.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipelineByPropertyName)]
        [string] $UserId,

        [Parameter(Mandatory, Position = 1, ValueFromPipelineByPropertyName)]
        [string] $Name,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        if ($PSCmdlet.ShouldProcess("$UserId!$Name", 'Remove Proxmox API token')) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Delete -Path "/access/users/$([uri]::EscapeDataString($UserId))/token/$([uri]::EscapeDataString($Name))" | Out-Null
        }
    }
}