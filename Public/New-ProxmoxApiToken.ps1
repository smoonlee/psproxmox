function New-ProxmoxApiToken {
    <#
    .SYNOPSIS
    Creates a Proxmox API token.

    .DESCRIPTION
    Creates an API token for a user. Proxmox returns the secret only once; it is returned as a SecureString, and -SaveAs stores the token straight into a SecretManagement vault together with the current connection's server settings, ready for Connect-ProxmoxServer -CredentialName. A token with privilege separation has no permissions until you grant them with Grant-ProxmoxPermission.

    .PARAMETER UserId
    User to create the token for, for example automation@pve. Accepted from the pipeline by property name.

    .PARAMETER Name
    Name of the token: a letter followed by letters, digits, dots, hyphens, or underscores.

    .PARAMETER Comment
    Comment.

    .PARAMETER Expires
    When the token expires. By default it never expires.

    .PARAMETER PrivilegeSeparation
    Give the token only the permissions granted to it ($true, the default), or all of its user's permissions ($false).

    .PARAMETER SaveAs
    Save the token as a credential with this name, with the current connection's server, port, default node, and certificate setting.

    .PARAMETER Vault
    SecretManagement vault for -SaveAs. Defaults to the default vault.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or its name. Defaults to the default connection. Accepted from the pipeline by property name.

    .EXAMPLE
    New-ProxmoxApiToken automation@pve deploy -SaveAs lab-deploy |
        Grant-ProxmoxPermission -Role PVEVMAdmin, PVEDatastoreUser, PVESDNUser

    Creates a token, saves it to the vault, and grants it VM administration on the whole cluster.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingConvertToSecureStringWithPlainText', '', Justification = 'Proxmox returns the new token secret in plain text once; it is converted to a SecureString straight away.')]
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipelineByPropertyName)]
        [string] $UserId,

        [Parameter(Mandatory, Position = 1)]
        [ValidatePattern('^[A-Za-z][A-Za-z0-9._-]*$')]
        [string] $Name,

        [string] $Comment,

        [datetime] $Expires,

        [bool] $PrivilegeSeparation = $true,

        [string] $SaveAs,

        [string] $Vault,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection

        $body = @{ privsep = $PrivilegeSeparation }
        if ($Comment) { $body.comment = $Comment }
        if ($PSBoundParameters.ContainsKey('Expires')) { $body.expire = ([DateTimeOffset] $Expires).ToUnixTimeSeconds() }

        if ($PSCmdlet.ShouldProcess("$UserId!$Name", 'Create Proxmox API token')) {
            $created = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path "/access/users/$([uri]::EscapeDataString($UserId))/token/$([uri]::EscapeDataString($Name))" -Body $body
            # The secret is only ever returned once; keep it out of plain-text output.
            $secret = ConvertTo-SecureString -String ([string] $created.value) -AsPlainText -Force
            $tokenId = if ($created.'full-tokenid') { $created.'full-tokenid' } else { "$UserId!$Name" }

            if ($SaveAs) {
                $saveParameters = @{
                    Name = $SaveAs
                    ApiTokenId = $tokenId
                    ApiTokenSecret = $secret
                    Server = $resolvedConnection.Server
                    Port = $resolvedConnection.Port
                    SkipCertificateCheck = [bool] $resolvedConnection.SkipCertificateCheck
                }
                if ($resolvedConnection.DefaultNode) { $saveParameters.DefaultNode = $resolvedConnection.DefaultNode }
                if ($Vault) { $saveParameters.Vault = $Vault }
                Save-ProxmoxCredential @saveParameters
            }

            [pscustomobject][ordered]@{
                PSTypeName = 'PSProxmox.NewApiToken'
                TokenId = $tokenId
                Secret = $secret
                PrivilegeSeparation = $PrivilegeSeparation
                SavedAs = $SaveAs
                Connection = $resolvedConnection.Id
            }
        }
    }
}