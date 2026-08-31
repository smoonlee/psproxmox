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

        [switch] $SkipLogin
    )

    $headers = @{}
    if ($Connection.ApiTokenId) {
        $secret = ConvertTo-ProxmoxPlainText -SecureString $Connection.ApiTokenSecret
        $headers.Authorization = "PVEAPIToken=$($Connection.ApiTokenId)=$secret"
    }
    elseif ($Method -ne 'Get' -and $Connection.CsrfPreventionToken) {
        $headers.CSRFPreventionToken = $Connection.CsrfPreventionToken
    }
    elseif (-not $SkipLogin -and -not $Connection.CsrfPreventionToken) {
        Invoke-ProxmoxLogin -Connection $Connection
        if ($Method -ne 'Get' -and $Connection.CsrfPreventionToken) {
            $headers.CSRFPreventionToken = $Connection.CsrfPreventionToken
        }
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
        Headers = $headers
        ErrorAction = 'Stop'
    }

    if ($Body) {
        $parameters.Body = ConvertTo-ProxmoxFormBody -Body $Body
        $parameters.ContentType = 'application/x-www-form-urlencoded'
    }

    if ($Connection.SkipCertificateCheck) {
        $parameters.SkipCertificateCheck = $true
    }

    try {
        $response = Invoke-RestMethod @parameters
    }
    catch {
        $message = $_.Exception.Message
        if ($_.ErrorDetails.Message) {
            $message = $_.ErrorDetails.Message
        }
        throw "Proxmox API request failed: $message"
    }

    if ($null -ne $response.data) {
        return $response.data
    }

    $response
}
