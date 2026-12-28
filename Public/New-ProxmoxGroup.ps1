function New-ProxmoxGroup {
    <#
    .SYNOPSIS
    Creates a Proxmox group.

    .DESCRIPTION
    Creates a user group. Grant roles to the group with Grant-ProxmoxPermission and add users with Add-ProxmoxGroupMember.

    .PARAMETER Name
    Name of the group: letters, digits, dots, hyphens, and underscores.

    .PARAMETER Comment
    Comment.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER PassThru
    Return the new group.

    .EXAMPLE
    New-ProxmoxGroup helpdesk -Comment 'Helpdesk staff'
    Grant-ProxmoxPermission -Principal helpdesk -Role PVEVMUser -Path /vms

    Creates a helpdesk group and lets it use all VMs.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('PSProxmox.Group')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [ValidatePattern('^[A-Za-z0-9._-]+$')]
        [string] $Name,

        [string] $Comment,

        [object] $Connection,

        [switch] $PassThru
    )

    $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
    $body = @{ groupid = $Name }
    if ($Comment) { $body.comment = $Comment }

    if ($PSCmdlet.ShouldProcess($Name, 'Create Proxmox group')) {
        Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path '/access/groups' -Body $body | Out-Null
        if ($PassThru) {
            Get-ProxmoxGroup -Name $Name -Connection $resolvedConnection
        }
    }
}