function Invoke-ProxmoxLogin {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object] $Connection
    )

    if ($Connection.ApiTokenId) {
        return
    }

    if (-not $Connection.Credential) {
        throw 'A PSCredential or API token is required to connect to Proxmox.'
    }

    $loginBody = @{
        username = $Connection.Credential.UserName
        password = $Connection.Credential.GetNetworkCredential().Password
    }

    $response = Invoke-ProxmoxApiRequest -Connection $Connection -Method Post -Path '/access/ticket' -Body $loginBody -SkipLogin
    if (-not $response.ticket) {
        throw 'Proxmox did not return an authentication ticket.'
    }

    $cookie = [System.Net.Cookie]::new('PVEAuthCookie', $response.ticket, '/', $Connection.Server)
    $Connection.Session.Cookies.Add(([uri]$Connection.BaseUri), $cookie)
    $Connection.CsrfPreventionToken = $response.CSRFPreventionToken
    $Connection | Add-Member -NotePropertyName TicketIssuedAt -NotePropertyValue ([datetime]::UtcNow) -Force
}
