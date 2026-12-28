function New-ProxmoxConnection {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Only builds an in-memory object; Connect-ProxmoxServer registers it.')]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Server,

        [int] $Port = 8006,

        [pscredential] $Credential,

        [string] $ApiTokenId,

        [securestring] $ApiTokenSecret,

        [switch] $SkipCertificateCheck,

        [string] $DefaultNode,

        [string] $Name
    )

    $serverName = $Server -replace '^https?://', ''
    $baseUri = [uri]"https://$serverName`:$Port/api2/json"
    $id = if ($Name) { $Name } else { $serverName.ToLowerInvariant() }

    $connection = [pscustomobject]@{
        PSTypeName = 'PSProxmox.Connection'
        Id = $id
        Server = $serverName
        Port = $Port
        BaseUri = $baseUri.AbsoluteUri.TrimEnd('/')
        Credential = $Credential
        ApiTokenId = $ApiTokenId
        ApiTokenSecret = $ApiTokenSecret
        SkipCertificateCheck = [bool]$SkipCertificateCheck
        DefaultNode = $DefaultNode
        Session = [Microsoft.PowerShell.Commands.WebRequestSession]::new()
        CsrfPreventionToken = $null
        TicketIssuedAt = $null
        ConnectedAt = [datetimeoffset]::UtcNow
    }

    $connection
}
