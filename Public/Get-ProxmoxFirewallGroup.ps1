function Get-ProxmoxFirewallGroup {
    <#
    .SYNOPSIS
    Gets Proxmox firewall security groups.

    .DESCRIPTION
    Lists the cluster's security groups with their rules. A security group is a reusable, named set of rules that you apply to VMs, containers, nodes, or the cluster with New-ProxmoxFirewallRule -SecurityGroup.

    .PARAMETER Name
    Only return security groups with this name. Wildcards are supported.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Get-ProxmoxFirewallGroup

    Lists all security groups and how many rules each has.

    .EXAMPLE
    (Get-ProxmoxFirewallGroup -Name webservers).Rules

    Lists the rules in the webservers group.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    [OutputType('PSProxmox.FirewallGroup')]
    param(
        [Parameter(Position = 0)]
        [SupportsWildcards()]
        [string] $Name,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection

        $groups = @(Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path '/cluster/firewall/groups')
        if ($Name) {
            $groups = @($groups | Where-Object { $_.group -like $Name })
            if ($groups.Count -eq 0 -and -not [WildcardPattern]::ContainsWildcardCharacters($Name)) {
                Write-Error "No security group named '$Name' was found."
                return
            }
        }

        foreach ($group in ($groups | Sort-Object group)) {
            $rules = @(Get-ProxmoxFirewallRule -Group $group.group -Connection $resolvedConnection)
            [pscustomobject][ordered]@{
                PSTypeName = 'PSProxmox.FirewallGroup'
                Name = $group.group
                Comment = $group.comment
                RuleCount = $rules.Count
                Rules = $rules
                Connection = $resolvedConnection.Id
            }
        }
    }
}
