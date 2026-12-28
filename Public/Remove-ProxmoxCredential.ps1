function Remove-ProxmoxCredential {
    <#
    .SYNOPSIS
    Deletes a saved Proxmox credential.

    .DESCRIPTION
    Deletes a credential saved with Save-ProxmoxCredential. If -Vault is omitted, the vault that holds the credential is found automatically.

    .PARAMETER Name
    Name of the credential to delete.

    .PARAMETER Vault
    Vault that holds the credential. Defaults to the vault where it is found; an error is returned if it is found in more than one.

    .EXAMPLE
    Remove-ProxmoxCredential -Name lab-pve-token

    Deletes the lab-pve-token credential.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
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
        # Remove-Secret requires -Vault, so resolve it from the secret when not supplied.
        if (-not $Vault) {
            $secretInfo = @(Get-SecretInfo -Name $Name -ErrorAction Stop | Where-Object Name -EQ $Name)
            if ($secretInfo.Count -eq 0) {
                throw "Saved Proxmox credential '$Name' was not found."
            }
            if ($secretInfo.Count -gt 1) {
                throw "Saved Proxmox credential '$Name' exists in multiple vaults ($($secretInfo.VaultName -join ', ')). Specify -Vault."
            }
            $Vault = $secretInfo[0].VaultName
        }

        Remove-Secret -Name $Name -Vault $Vault -ErrorAction Stop
    }
}
