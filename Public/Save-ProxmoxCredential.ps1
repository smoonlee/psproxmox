function Save-ProxmoxCredential {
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

    Set-Secret @parameters
}
