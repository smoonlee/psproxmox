function Get-ProxmoxCredential {
    <#
    .SYNOPSIS
    Lists saved Proxmox credentials and their connection settings.

    .DESCRIPTION
    Lists secrets in SecretManagement vaults, with any connection settings saved by Save-ProxmoxCredential or Set-ProxmoxCredential. Secret values are not returned.

    .PARAMETER Name
    Names to list. Supports wildcards. Defaults to *.

    .PARAMETER Vault
    Vault to list. Defaults to all vaults.

    .EXAMPLE
    Get-ProxmoxCredential

    Lists saved credentials.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    [OutputType('PSProxmox.SavedCredential')]
    param(
        [SupportsWildcards()]
        [string] $Name = '*',

        [string] $Vault
    )

    if (-not (Get-Module -ListAvailable -Name Microsoft.PowerShell.SecretManagement)) {
        throw 'Install Microsoft.PowerShell.SecretManagement to list saved Proxmox credentials.'
    }

    Import-Module Microsoft.PowerShell.SecretManagement -ErrorAction Stop

    $parameters = @{ Name = $Name; ErrorAction = 'Stop' }
    if ($Vault) {
        $parameters.Vault = $Vault
    }

    foreach ($secretInfo in Get-SecretInfo @parameters) {
        $metadata = if ($secretInfo.Metadata) { $secretInfo.Metadata } else { @{} }
        [pscustomobject][ordered]@{
            PSTypeName = 'PSProxmox.SavedCredential'
            Name = $secretInfo.Name
            Type = [string] $secretInfo.Type
            Server = $metadata['Server']
            Port = $metadata['Port']
            DefaultNode = $metadata['DefaultNode']
            SkipCertificateCheck = [int] $metadata['SkipCertificateCheck'] -eq 1
            VaultName = $secretInfo.VaultName
        }
    }
}
