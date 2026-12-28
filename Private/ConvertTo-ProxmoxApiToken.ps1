function ConvertTo-ProxmoxApiToken {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object] $Token,

        [Parameter(Mandatory)]
        [string] $UserId,

        [Parameter(Mandatory)]
        [object] $Connection
    )

    [pscustomobject][ordered]@{
        PSTypeName = 'PSProxmox.ApiToken'
        TokenId = "$UserId!$($Token.tokenid)"
        UserId = $UserId
        Name = $Token.tokenid
        PrivilegeSeparation = "$($Token.privsep)" -ne '0'
        Expires = ConvertFrom-ProxmoxEpoch -Value $Token.expire
        Comment = $Token.comment
        Connection = $Connection.Id
    }
}