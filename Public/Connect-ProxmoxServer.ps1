function Connect-ProxmoxServer {
    [CmdletBinding(DefaultParameterSetName = 'Credential')]
    param(
        [Parameter(Mandatory)]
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
            $ApiTokenId = $secret.ApiTokenId
            $ApiTokenSecret = $secret.ApiTokenSecret
        }
        elseif ($secret['ApiTokenId'] -and $secret['ApiTokenSecret']) {
            $ApiTokenId = $secret['ApiTokenId']
            $ApiTokenSecret = $secret['ApiTokenSecret']
        }
        else {
            throw "Secret '$CredentialName' must be a PSCredential or an object with ApiTokenId and ApiTokenSecret."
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
