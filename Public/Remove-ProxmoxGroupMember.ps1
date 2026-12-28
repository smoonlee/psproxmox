function Remove-ProxmoxGroupMember {
    <#
    .SYNOPSIS
    Removes users from a Proxmox group.

    .DESCRIPTION
    Removes users from a group, keeping their other group memberships, similar to Remove-LocalGroupMember. Users who aren't in the group are left unchanged.

    .PARAMETER Group
    Group to remove the users from.

    .PARAMETER UserId
    Users to remove. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Remove-ProxmoxGroupMember -Group helpdesk -UserId alice@pve

    Removes alice@pve from the helpdesk group.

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
            $userPath = "/access/users/$([uri]::EscapeDataString($user))"
            $current = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path $userPath
            $groups = @(@($current.groups) | ForEach-Object { "$_" -split ',' } | Where-Object { $_ })
            if ($groups -notcontains $Group) {
                Write-Verbose "$user isn't a member of '$Group'."
                continue
            }

            if ($PSCmdlet.ShouldProcess($user, "Remove from Proxmox group '$Group'")) {
                $remaining = @($groups | Where-Object { $_ -ne $Group }) -join ','
                Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Put -Path $userPath -Body @{ groups = $remaining } | Out-Null
            }
        }
    }
}