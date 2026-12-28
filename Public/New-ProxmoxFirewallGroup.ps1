function New-ProxmoxFirewallGroup {
    <#
    .SYNOPSIS
    Creates a Proxmox firewall security group.

    .DESCRIPTION
    Creates an empty security group at cluster level. Add rules to it with New-ProxmoxFirewallRule -Group, then apply it with New-ProxmoxFirewallRule -SecurityGroup.

    .PARAMETER Name
    Name of the group: 2 to 18 letters, digits, hyphens, or underscores, starting with a letter.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Comment
    Comment that describes the group.

    .PARAMETER PassThru
    Return the created group.

    .EXAMPLE
    New-ProxmoxFirewallGroup -Name webservers -Comment 'HTTP and HTTPS'
    New-ProxmoxFirewallRule -Group webservers -Direction In -Action Accept -Macro HTTPS

    Creates a security group and adds an HTTPS rule to it.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('PSProxmox.FirewallGroup')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [ValidateLength(2, 18)]
        [ValidatePattern('^[A-Za-z][A-Za-z0-9_-]+$')]
        [string] $Name,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [ValidateNotNullOrEmpty()]
        [string] $Comment,

        [switch] $PassThru
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection

        $body = @{ group = $Name }
        if ($PSBoundParameters.ContainsKey('Comment')) { $body.comment = $Comment }

        if ($PSCmdlet.ShouldProcess("/cluster/firewall/groups/$Name", 'Create firewall security group')) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path '/cluster/firewall/groups' -Body $body | Out-Null
            if ($PassThru) {
                Get-ProxmoxFirewallGroup -Name $Name -Connection $resolvedConnection
            }
        }
    }
}
