function Remove-ProxmoxFirewallGroup {
    <#
    .SYNOPSIS
    Deletes a Proxmox firewall security group.

    .DESCRIPTION
    Deletes a security group. Proxmox only deletes empty groups; -Force deletes the group's rules first. Remove the rules that apply the group (type Group) from VMs, containers, nodes, and the cluster before deleting it, because Proxmox doesn't check whether it is still in use. Asks for confirmation unless -Confirm:$false is used.

    .PARAMETER Name
    Name of the group to delete. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Force
    Delete the group's rules first so that a group that still has rules can be deleted.

    .EXAMPLE
    Remove-ProxmoxFirewallGroup -Name oldgroup

    Deletes the empty security group oldgroup.

    .EXAMPLE
    Get-ProxmoxFirewallGroup -Name test* | Remove-ProxmoxFirewallGroup -Force

    Deletes every security group whose name starts with test, including their rules.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipelineByPropertyName)]
        [ValidateNotNullOrEmpty()]
        [string] $Name,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [switch] $Force
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $groupPath = "/cluster/firewall/groups/$([uri]::EscapeDataString($Name))"

        if (-not $PSCmdlet.ShouldProcess($groupPath, 'Delete firewall security group')) {
            return
        }

        if ($Force) {
            # Proxmox only deletes empty groups; remove the rules from the bottom up so positions stay valid.
            $rules = @(Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path $groupPath)
            foreach ($position in ($rules | ForEach-Object { [int] $_.pos } | Sort-Object -Descending)) {
                Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Delete -Path "$groupPath/$position" | Out-Null
            }
        }

        Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Delete -Path $groupPath | Out-Null
    }
}
