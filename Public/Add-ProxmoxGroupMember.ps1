function Add-ProxmoxGroupMember {
    <#
    .SYNOPSIS
    Adds users to a Proxmox group.

    .DESCRIPTION
    Adds users to a group, keeping their other group memberships, similar to Add-LocalGroupMember.

    .PARAMETER Group
    Group to add the users to.

    .PARAMETER UserId
    Users to add, for example alice@pve. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Get-ProxmoxUser '*@pve' | Add-ProxmoxGroupMember -Group helpdesk

    Adds every user in the pve realm to the helpdesk group.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string] $Group,

        [Parameter(Mandatory, Position = 1, ValueFromPipelineByPropertyName)]
        [string[]] $UserId,

        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        foreach ($user in $UserId) {
            if ($PSCmdlet.ShouldProcess($user, "Add to Proxmox group '$Group'")) {
                # 'append' adds the group to the user's existing groups instead of replacing them.
                Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Put -Path "/access/users/$([uri]::EscapeDataString($user))" -Body @{ groups = $Group; append = $true } | Out-Null
            }
        }
    }
}