function Connect-ProxmoxServer {
    <#
    .SYNOPSIS
    Connects to a Proxmox VE server.

    .DESCRIPTION
    Creates a connection to the Proxmox VE API and registers it for later commands. The first connection becomes the default, so other commands can omit -Connection. Authenticate with an API token (recommended), a user name and password, or a credential saved with Save-ProxmoxCredential. A saved credential can also supply the server, port, default node, and certificate setting.

    .PARAMETER Server
    Host name or IP address of the Proxmox server. Optional with -CredentialName when the credential has a saved server.

    .PARAMETER Port
    API port. Defaults to 8006.

    .PARAMETER Credential
    User name, including the realm (for example root@pam), and password. Logs in immediately to get a ticket, which is renewed automatically.

    .PARAMETER ApiTokenId
    Full API token ID, for example root@pam!automation.

    .PARAMETER ApiTokenSecret
    API token secret.

    .PARAMETER CredentialName
    Name of a credential saved with Save-ProxmoxCredential. Its saved connection settings are used unless you pass them explicitly.

    .PARAMETER Vault
    SecretManagement vault to read -CredentialName from.

    .PARAMETER Name
    Name for the connection, used with -Connection on other commands. Defaults to the server name.

    .PARAMETER DefaultNode
    Node used by commands that are called without -Node.

    .PARAMETER SkipCertificateCheck
    Accept the server's certificate without validating it, for example a self-signed certificate on a new install.

    .PARAMETER Default
    Make this the default connection even if another connection exists.

    .EXAMPLE
    Connect-ProxmoxServer -CredentialName lab-pve-token

    Connects with a saved API token, using the server and node saved with it.

    .EXAMPLE
    $secret = Read-Host 'Token secret' -AsSecureString
    Connect-ProxmoxServer -Server pve01.lab -ApiTokenId 'root@pam!automation' -ApiTokenSecret $secret -DefaultNode pve01 -SkipCertificateCheck

    Connects with an API token typed in at the prompt.

    .EXAMPLE
    Connect-ProxmoxServer -Server pve01.lab -Credential (Get-Credential root@pam) -Name lab

    Connects with a user name and password and names the connection lab.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingConvertToSecureStringWithPlainText', '', Justification = 'Converts a token secret that a vault returned as plain text, so it is held as a SecureString.')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingPlainTextForPassword', 'CredentialName', Justification = 'The name of a saved credential, not a secret.')]
    [CmdletBinding(DefaultParameterSetName = 'Credential')]
    param(
        [Parameter(ParameterSetName = 'Credential', Mandatory)]
        [Parameter(ParameterSetName = 'ApiToken', Mandatory)]
        [Parameter(ParameterSetName = 'SavedSecret')]
        [string] $Server,

        [int] $Port = 8006,

        [Parameter(ParameterSetName = 'Credential')]
        [pscredential] $Credential,

        [Parameter(ParameterSetName = 'ApiToken', Mandatory)]
        [string] $ApiTokenId,

        [Parameter(ParameterSetName = 'ApiToken', Mandatory)]
        [securestring] $ApiTokenSecret,

        [Parameter(ParameterSetName = 'SavedSecret', Mandatory)]
        [string] $CredentialName,

        [Parameter(ParameterSetName = 'SavedSecret')]
        [string] $Vault,

        [string] $Name,

        [string] $DefaultNode,

        [switch] $SkipCertificateCheck,

        [switch] $Default
    )

    if ($PSCmdlet.ParameterSetName -eq 'SavedSecret') {
        $secret = Get-ProxmoxSecret -Name $CredentialName -Vault $Vault
        if ($secret -is [pscredential]) {
            $Credential = $secret
        }
        elseif ($secret.ApiTokenId -and $secret.ApiTokenSecret) {
            # SecretStore returns hashtable string values as SecureString.
            $ApiTokenId = if ($secret.ApiTokenId -is [securestring]) {
                ConvertTo-ProxmoxPlainText -SecureString $secret.ApiTokenId
            }
            else {
                [string] $secret.ApiTokenId
            }
            $ApiTokenSecret = if ($secret.ApiTokenSecret -is [securestring]) {
                $secret.ApiTokenSecret
            }
            else {
                ConvertTo-SecureString -String ([string] $secret.ApiTokenSecret) -AsPlainText -Force
            }
        }
        else {
            throw "Secret '$CredentialName' must be a PSCredential or an object with ApiTokenId and ApiTokenSecret."
        }

        # Connection settings saved with the credential apply unless passed explicitly.
        $metadata = (Get-ProxmoxSecretInfo -Name $CredentialName -Vault $Vault).Metadata
        if ($metadata) {
            if (-not $PSBoundParameters.ContainsKey('Server') -and $metadata['Server']) { $Server = $metadata['Server'] }
            if (-not $PSBoundParameters.ContainsKey('Port') -and $metadata['Port']) { $Port = [int] $metadata['Port'] }
            if (-not $PSBoundParameters.ContainsKey('DefaultNode') -and $metadata['DefaultNode']) { $DefaultNode = $metadata['DefaultNode'] }
            if (-not $PSBoundParameters.ContainsKey('SkipCertificateCheck') -and $metadata['SkipCertificateCheck']) { $SkipCertificateCheck = [int] $metadata['SkipCertificateCheck'] -eq 1 }
        }

        if (-not $Server) {
            throw "Saved credential '$CredentialName' has no server. Pass -Server, or save one with: Set-ProxmoxCredential -Name '$CredentialName' -Server <host>"
        }
    }

    $connection = New-ProxmoxConnection -Server $Server -Port $Port -Credential $Credential -ApiTokenId $ApiTokenId -ApiTokenSecret $ApiTokenSecret -SkipCertificateCheck:$SkipCertificateCheck -DefaultNode $DefaultNode -Name $Name

    if ($Credential) {
        Invoke-ProxmoxLogin -Connection $connection
    }

    $script:ProxmoxConnections[$connection.Id] = $connection
    if ($Default -or -not $script:DefaultProxmoxConnectionId) {
        $script:DefaultProxmoxConnectionId = $connection.Id
    }

    $connection
}
