function Get-ProxmoxSecretInfo {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Name,

        [string] $Vault
    )

    if (-not (Get-Module -ListAvailable -Name Microsoft.PowerShell.SecretManagement)) {
        throw 'Microsoft.PowerShell.SecretManagement is required for saved Proxmox credentials.'
    }

    Import-Module Microsoft.PowerShell.SecretManagement -ErrorAction Stop

    $parameters = @{ Name = $Name; ErrorAction = 'Stop' }
    if ($Vault) {
        $parameters.Vault = $Vault
    }

    Get-SecretInfo @parameters | Where-Object Name -EQ $Name | Select-Object -First 1
}
