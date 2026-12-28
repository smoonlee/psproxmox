function Get-ProxmoxFirewallIPSet {
    <#
    .SYNOPSIS
    Gets Proxmox firewall IP sets.

    .DESCRIPTION
    Lists IP sets with their entries. An IP set is a named list of addresses and networks that rules can refer to as +name in -Source or -Destination. Cluster IP sets can be used by every firewall; VM and container IP sets only by that guest. Each entry shows its CIDR, comment, and NoMatch (an exception that excludes the address from the set).

    .PARAMETER Name
    Only return IP sets with this name. Wildcards are supported.

    .PARAMETER Scope
    Where the IP set lives: Cluster (usable by every firewall), VM, or Container. Nodes have no IP sets of their own. Defaults to VM when -VMId is given and to Cluster otherwise. Accepted from the pipeline by property name.

    .PARAMETER VMId
    ID of the VM or container whose firewall to use. Accepted from the pipeline by property name, so objects from Get-ProxmoxVM can be piped in. For containers, also pass -Scope Container.

    .PARAMETER Node
    Node the VM or container is on. Defaults to the connection's default node. Not used at cluster level. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Get-ProxmoxFirewallIPSet

    Lists the cluster IP sets.

    .EXAMPLE
    (Get-ProxmoxFirewallIPSet -Name trusted).Entries

    Lists the entries of the trusted IP set.

    .EXAMPLE
    Get-ProxmoxFirewallIPSet -VMId 101

    Lists the IP sets of VM 101.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    [OutputType('PSProxmox.FirewallIPSet')]
    param(
        [Parameter(Position = 0)]
        [SupportsWildcards()]
        [string] $Name,

        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateSet('Cluster', 'VM', 'Container')]
        [string] $Scope,

        [Parameter(ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $target = Resolve-ProxmoxFirewallPath -Scope $Scope -VMId $VMId -Node $Node -Connection $resolvedConnection -AllowedScope Cluster, VM, Container

        $sets = @(Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "$($target.Path)/ipset")
        if ($Name) {
            $sets = @($sets | Where-Object { $_.name -like $Name })
            if ($sets.Count -eq 0 -and -not [WildcardPattern]::ContainsWildcardCharacters($Name)) {
                Write-Error "No IP set named '$Name' was found."
                return
            }
        }

        foreach ($set in ($sets | Sort-Object name)) {
            $entries = @(Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "$($target.Path)/ipset/$([uri]::EscapeDataString($set.name))" |
                ForEach-Object {
                    [pscustomobject][ordered]@{
                        PSTypeName = 'PSProxmox.FirewallIPSetEntry'
                        IPSetName = $set.name
                        CIDR = $_.cidr
                        NoMatch = "$($_.nomatch)" -eq '1'
                        Comment = $_.comment
                        Scope = $target.Scope
                        VMId = $target.VMId
                        Node = $target.Node
                        Connection = $resolvedConnection.Id
                    }
                })

            [pscustomobject][ordered]@{
                PSTypeName = 'PSProxmox.FirewallIPSet'
                Name = $set.name
                Comment = $set.comment
                EntryCount = $entries.Count
                Entries = $entries
                Scope = $target.Scope
                VMId = $target.VMId
                Node = $target.Node
                Connection = $resolvedConnection.Id
            }
        }
    }
}
