function New-ProxmoxUser {
    <#
    .SYNOPSIS
    Creates a Proxmox user.

    .DESCRIPTION
    Creates a user. Users in the pve realm can be given a password; users in other realms, such as pam, must already exist on the system or directory.

    .PARAMETER UserId
    User ID including the realm, for example automation@pve.

    .PARAMETER Password
    Initial password, for users in the pve realm.

    .PARAMETER Email
    Email address.

    .PARAMETER FirstName
    First name.

    .PARAMETER LastName
    Last name.

    .PARAMETER Comment
    Comment.

    .PARAMETER Group
    Groups to add the user to.

    .PARAMETER Expires
    When the account expires. By default it never expires.

    .PARAMETER Disabled
    Create the account disabled.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER PassThru
    Return the new user.

    .EXAMPLE
    New-ProxmoxUser automation@pve -Comment 'Automation account' -PassThru

    Creates a user for automation, to own API tokens.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('PSProxmox.User')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [ValidatePattern('^[^@!:\s]+@[^@!:\s]+$')]
        [string] $UserId,

        [securestring] $Password,

        [string] $Email,

        [string] $FirstName,

        [string] $LastName,

        [string] $Comment,

        [string[]] $Group,

        [datetime] $Expires,

        [switch] $Disabled,

        [object] $Connection,

        [switch] $PassThru
    )

    $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection

    $body = @{ userid = $UserId; enable = -not $Disabled }
    if ($Password) { $body.password = ConvertTo-ProxmoxPlainText -SecureString $Password }
    if ($Group) { $body.groups = $Group -join ',' }
    if ($PSBoundParameters.ContainsKey('Expires')) { $body.expire = ([DateTimeOffset] $Expires).ToUnixTimeSeconds() }
    Add-ProxmoxVMConfigParameter -Body $body -Parameters @{ email = $Email; firstname = $FirstName; lastname = $LastName; comment = $Comment }

    if ($PSCmdlet.ShouldProcess($UserId, 'Create Proxmox user')) {
        Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path '/access/users' -Body $body | Out-Null
        if ($PassThru) {
            Get-ProxmoxUser -UserId $UserId -Connection $resolvedConnection
        }
    }
}