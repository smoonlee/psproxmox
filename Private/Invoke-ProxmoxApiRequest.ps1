function Invoke-ProxmoxApiRequest {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object] $Connection,

        [Parameter(Mandatory)]
        [ValidateSet('Get', 'Post', 'Put', 'Delete')]
        [string] $Method,

        [Parameter(Mandatory)]
        [string] $Path,

        [hashtable] $Query,

        [hashtable] $Body,

        # Sent as JSON, for endpoints that take arrays or nested values that form encoding can't express.
        [object] $JsonBody,

        # Sent as multipart/form-data, for file uploads. Values can be strings or FileInfo objects.
        [System.Collections.IDictionary] $Form,

        [switch] $SkipLogin
    )

    # Password logins use a ticket that Proxmox expires after two hours; renew it well before then.
    $ticketRenewAfter = [timespan]::FromMinutes(90)
    $useTicket = -not $Connection.ApiTokenId -and -not $SkipLogin
    if ($useTicket) {
        $ticketIssuedAt = $Connection.PSObject.Properties['TicketIssuedAt'].Value
        $ticketIsOld = $ticketIssuedAt -and ([datetime]::UtcNow - $ticketIssuedAt) -gt $ticketRenewAfter
        if (-not $Connection.CsrfPreventionToken -or ($ticketIsOld -and $Connection.Credential)) {
            Invoke-ProxmoxLogin -Connection $Connection
        }
    }

    $secret = $null
    if ($Connection.ApiTokenId) {
        $secret = ConvertTo-ProxmoxPlainText -SecureString $Connection.ApiTokenSecret
    }

    $uriBuilder = [System.UriBuilder]::new("$($Connection.BaseUri)/$($Path.TrimStart('/'))")
    if ($Query) {
        $queryParts = foreach ($key in $Query.Keys) {
            if ($null -ne $Query[$key]) {
                '{0}={1}' -f [uri]::EscapeDataString($key), [uri]::EscapeDataString([string]$Query[$key])
            }
        }
        $uriBuilder.Query = $queryParts -join '&'
    }

    $parameters = @{
        Method = $Method
        Uri = $uriBuilder.Uri
        WebSession = $Connection.Session
        # Proxmox's 'PVEAPIToken=user!id=secret' value doesn't match .NET's '<scheme> <parameter>' Authorization format.
        SkipHeaderValidation = $true
        ErrorAction = 'Stop'
    }

    if ($Body) {
        $parameters.Body = ConvertTo-ProxmoxFormBody -Body $Body
        $parameters.ContentType = 'application/x-www-form-urlencoded'
    }
    elseif ($null -ne $JsonBody) {
        $parameters.Body = ConvertTo-Json -InputObject $JsonBody -Depth 10 -Compress
        $parameters.ContentType = 'application/json'
    }
    elseif ($Form) {
        $parameters.Form = $Form
    }

    if ($Connection.SkipCertificateCheck) {
        $parameters.SkipCertificateCheck = $true
    }

    $attempt = 0
    $failure = $null
    while ($true) {
        $attempt++
        $headers = @{}
        if ($secret) {
            $headers.Authorization = "PVEAPIToken=$($Connection.ApiTokenId)=$secret"
        }
        elseif ($Method -ne 'Get' -and $Connection.CsrfPreventionToken) {
            $headers.CSRFPreventionToken = $Connection.CsrfPreventionToken
        }
        $parameters.Headers = $headers

        try {
            $response = Invoke-RestMethod @parameters
            break
        }
        catch {
            # A ticket can still be rejected early, for example after a server restart; log in again once.
            $statusCode = $_.Exception.Response.StatusCode
            if ($useTicket -and $Connection.Credential -and $attempt -eq 1 -and $null -ne $statusCode -and [int] $statusCode -eq 401) {
                Invoke-ProxmoxLogin -Connection $Connection
                continue
            }

            # A busy node's proxy can drop a request (HTTP 596) or report its backend unavailable.
            # Reads are safe to repeat, so retry them a couple of times; changes are never retried.
            if ($Method -eq 'Get' -and $attempt -le 2 -and $null -ne $statusCode -and [int] $statusCode -in 502, 503, 504, 596) {
                Write-Verbose "Proxmox returned HTTP $([int] $statusCode) for GET $Path; retrying."
                Start-Sleep -Seconds (2 * $attempt)
                continue
            }

            $failure = $_
            break
        }
    }

    if ($failure) {
        $message = $failure.Exception.Message
        if ($failure.ErrorDetails.Message) {
            $message = $failure.ErrorDetails.Message
        }
        if ($secret) {
            $message = $message.Replace($secret, '***')
        }
        throw "Proxmox API request failed: $message"
    }

    if ($null -ne $response.data) {
        return $response.data
    }

    $response
}
