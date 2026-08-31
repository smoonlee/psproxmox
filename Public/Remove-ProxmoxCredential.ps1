function Remove-ProxmoxCredential {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [string] $Name,

        [string] $Vault
    )

    if (-not (Get-Module -ListAvailable -Name Microsoft.PowerShell.SecretManagement)) {
        throw 'Install Microsoft.PowerShell.SecretManagement to remove saved Proxmox credentials.'
    }

    Import-Module Microsoft.PowerShell.SecretManagement -ErrorAction Stop

    if ($PSCmdlet.ShouldProcess($Name, 'Remove saved Proxmox credential')) {
        $parameters = @{ Name = $Name; ErrorAction = 'Stop' }
        if ($Vault) {
            $parameters.Vault = $Vault
        }

        Remove-Secret @parameters
    }
}
