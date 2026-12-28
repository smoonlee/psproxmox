function Get-ProxmoxApiToken {
    <#
    .SYNOPSIS
    Lists Proxmox API tokens.

    .DESCRIPTION
    Lists the API tokens of a user, or of every user. Token secrets are never returned.

    .PARAMETER UserId
    User whose tokens to list. Defaults to every user. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or its name. Defaults to the default connection. Accepted from the pipeline by property name.

    .EXAMPLE
    Get-ProxmoxApiToken root@pam

    Lists the API tokens of root@pam.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    [OutputType('PSProxmox.ApiToken')]
    param(
        [Parameter(Position = 0, ValueFromPipelineByPropertyName)]
        [string] $UserId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection

        if ($UserId) {
            foreach ($token in @(Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/access/users/$([uri]::EscapeDataString($UserId))/token")) {
                ConvertTo-ProxmoxApiToken -Token $token -UserId $UserId -Connection $resolvedConnection
            }
            return
        }

        foreach ($user in @(Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path '/access/users' -Query @{ full = 1 }) | Sort-Object userid) {
            foreach ($token in @($user.tokens) | Where-Object { $_ }) {
                ConvertTo-ProxmoxApiToken -Token $token -UserId $user.userid -Connection $resolvedConnection
            }
        }
    }
}