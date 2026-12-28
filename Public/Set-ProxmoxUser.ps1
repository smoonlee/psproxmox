function Set-ProxmoxUser {
    <#
    .SYNOPSIS
    Changes a Proxmox user.

    .DESCRIPTION
    Enables or disables a user, changes their password, contact details, groups, comment, or expiry. Only the settings you specify change.

    .PARAMETER UserId
    User ID including the realm, for example automation@pve. Accepted from the pipeline by property name.

    .PARAMETER Enabled
    Enable ($true) or disable ($false) the account.

    .PARAMETER Password
    New password, for users in the pve realm.

    .PARAMETER Email
    Email address. Use an empty string to clear it.

    .PARAMETER FirstName
    First name. Use an empty string to clear it.

    .PARAMETER LastName
    Last name. Use an empty string to clear it.

    .PARAMETER Comment
    Comment. Use an empty string to clear it.

    .PARAMETER Group
    Groups the user belongs to, replacing the current ones. Use @() to remove the user from all groups.

    .PARAMETER Expires
    When the account expires.

    .PARAMETER NeverExpires
    Remove the account's expiry date.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or its name. Defaults to the default connection. Accepted from the pipeline by property name.

    .PARAMETER PassThru
    Return the updated user.

    .EXAMPLE
    Set-ProxmoxUser automation@pve -Enabled $false

    Disables the automation@pve account.

    .EXAMPLE
    Set-ProxmoxUser automation@pve -Password (Read-Host -AsSecureString)

    Changes the password of automation@pve.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('PSProxmox.User')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipelineByPropertyName)]
        [string] $UserId,

        [bool] $Enabled,

        [securestring] $Password,

        [AllowEmptyString()]
        [string] $Email,

        [AllowEmptyString()]
        [string] $FirstName,

        [AllowEmptyString()]
        [string] $LastName,

        [AllowEmptyString()]
        [string] $Comment,

        [AllowEmptyCollection()]
        [string[]] $Group,

        [datetime] $Expires,

        [switch] $NeverExpires,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [switch] $PassThru
    )

    process {
        if ($NeverExpires -and $PSBoundParameters.ContainsKey('Expires')) {
            throw '-Expires and -NeverExpires cannot be used together.'
        }

        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $userPath = "/access/users/$([uri]::EscapeDataString($UserId))"

        $body = @{}
        $delete = [System.Collections.Generic.List[string]]::new()
        if ($PSBoundParameters.ContainsKey('Enabled')) { $body.enable = $Enabled }
        foreach ($setting in @(@('Email', 'email'), @('FirstName', 'firstname'), @('LastName', 'lastname'), @('Comment', 'comment'))) {
            if ($PSBoundParameters.ContainsKey($setting[0])) {
                $value = $PSBoundParameters[$setting[0]]
                if ($value) { $body[$setting[1]] = $value } else { $delete.Add($setting[1]) }
            }
        }
        if ($PSBoundParameters.ContainsKey('Group')) {
            # An empty groups value removes the user from all groups.
            $body.groups = @($Group | Where-Object { $_ }) -join ','
        }
        if ($PSBoundParameters.ContainsKey('Expires')) { $body.expire = ([DateTimeOffset] $Expires).ToUnixTimeSeconds() }
        if ($NeverExpires) { $body.expire = 0 }
        if ($delete.Count) { $body.delete = $delete -join ',' }

        if ($body.Count -and $PSCmdlet.ShouldProcess($UserId, "Set Proxmox user ($(@($body.Keys | Sort-Object) -join ', '))")) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Put -Path $userPath -Body $body | Out-Null
        }

        if ($Password -and $PSCmdlet.ShouldProcess($UserId, 'Change Proxmox user password')) {
            $passwordBody = @{ userid = $UserId; password = ConvertTo-ProxmoxPlainText -SecureString $Password }
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Put -Path '/access/password' -Body $passwordBody | Out-Null
        }

        if ($PassThru) {
            Get-ProxmoxUser -UserId $UserId -Connection $resolvedConnection
        }
    }
}