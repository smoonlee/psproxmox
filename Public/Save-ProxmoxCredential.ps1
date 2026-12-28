function Save-ProxmoxCredential {
    <#
    .SYNOPSIS
    Saves a Proxmox API token or credential in a SecretManagement vault.

    .DESCRIPTION
    Saves an API token or a user name and password under a name, for use with Connect-ProxmoxServer -CredentialName. Connection settings (server, port, default node, and certificate check) can be saved with it as vault metadata, which is not encrypted. Requires Microsoft.PowerShell.SecretManagement and a registered vault.

    .PARAMETER Name
    Name to save the credential under.

    .PARAMETER Credential
    User name, including the realm (for example root@pam), and password.

    .PARAMETER ApiTokenId
    Full API token ID, for example root@pam!automation.

    .PARAMETER ApiTokenSecret
    API token secret.

    .PARAMETER Server
    Server to connect to with this credential.

    .PARAMETER Port
    API port to connect to, if not 8006.

    .PARAMETER DefaultNode
    Default node for connections made with this credential.

    .PARAMETER SkipCertificateCheck
    Skip certificate validation when connecting with this credential.

    .PARAMETER Vault
    Vault to save to. Defaults to the default vault.

    .EXAMPLE
    $secret = Read-Host 'Token secret' -AsSecureString
    Save-ProxmoxCredential -Name lab-pve-token -ApiTokenId 'root@pam!automation' -ApiTokenSecret $secret -Server 172.18.131.146 -DefaultNode pve -SkipCertificateCheck

    Saves an API token with the server to use it with.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(DefaultParameterSetName = 'Credential')]
    param(
        [Parameter(Mandatory)]
        [string] $Name,

        [Parameter(ParameterSetName = 'Credential', Mandatory)]
        [pscredential] $Credential,

        [Parameter(ParameterSetName = 'ApiToken', Mandatory)]
        [string] $ApiTokenId,

        [Parameter(ParameterSetName = 'ApiToken', Mandatory)]
        [securestring] $ApiTokenSecret,

        [ValidateNotNullOrEmpty()]
        [string] $Server,

        [ValidateRange(1, 65535)]
        [int] $Port,

        [string] $DefaultNode,

        [switch] $SkipCertificateCheck,

        [string] $Vault
    )

    if (-not (Get-Module -ListAvailable -Name Microsoft.PowerShell.SecretManagement)) {
        throw 'Install Microsoft.PowerShell.SecretManagement before saving Proxmox credentials.'
    }

    Import-Module Microsoft.PowerShell.SecretManagement -ErrorAction Stop

    $secret = if ($PSCmdlet.ParameterSetName -eq 'Credential') {
        $Credential
    }
    else {
        @{
            ApiTokenId = $ApiTokenId
            ApiTokenSecret = $ApiTokenSecret
        }
    }

    $parameters = @{ Name = $Name; Secret = $secret; ErrorAction = 'Stop' }
    if ($Vault) {
        $parameters.Vault = $Vault
    }

    # Connection settings are stored as non-secret vault metadata alongside the secret.
    $metadata = ConvertTo-ProxmoxCredentialMetadata -BoundParameters $PSBoundParameters
    if ($metadata.Count) {
        $parameters.Metadata = $metadata
    }

    Set-Secret @parameters
}
