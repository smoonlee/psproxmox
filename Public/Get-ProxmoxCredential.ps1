function Get-ProxmoxCredential {
    [CmdletBinding()]
    param(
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

    Get-SecretInfo @parameters
}
