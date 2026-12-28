function Set-ProxmoxCredential {
    <#
    .SYNOPSIS
    Changes the connection settings saved with a Proxmox credential.

    .DESCRIPTION
    Updates the server, port, default node, or certificate setting saved with a credential, without re-entering the secret. Only the settings you specify change.

    .PARAMETER Name
    Name of the saved credential. Accepted from the pipeline by property name.

    .PARAMETER Server
    Server to connect to with this credential.

    .PARAMETER Port
    API port to connect to.

    .PARAMETER DefaultNode
    Default node for connections made with this credential.

    .PARAMETER SkipCertificateCheck
    Skip certificate validation when connecting. Use -SkipCertificateCheck:$false to validate certificates again.

    .PARAMETER Vault
    Vault that holds the credential. Defaults to the vault where it is found.

    .EXAMPLE
    Set-ProxmoxCredential -Name lab-pve-token -Server 172.18.131.146 -DefaultNode pve -SkipCertificateCheck

    Saves a server and default node with an existing credential.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [string] $Name,

        [ValidateNotNullOrEmpty()]
        [string] $Server,

        [ValidateRange(1, 65535)]
        [int] $Port,

        [string] $DefaultNode,

        [switch] $SkipCertificateCheck,

        [Parameter(ValueFromPipelineByPropertyName)]
        [Alias('VaultName')]
        [string] $Vault
    )

    process {
        $secretInfo = Get-ProxmoxSecretInfo -Name $Name -Vault $Vault
        if (-not $secretInfo) {
            throw "Saved Proxmox credential '$Name' was not found."
        }

        $metadata = ConvertTo-ProxmoxCredentialMetadata -BoundParameters $PSBoundParameters -Existing $secretInfo.Metadata
        if ($PSCmdlet.ShouldProcess($Name, 'Update saved Proxmox connection settings')) {
            Set-SecretInfo -Name $Name -Vault $secretInfo.VaultName -Metadata $metadata -ErrorAction Stop
        }
    }
}
