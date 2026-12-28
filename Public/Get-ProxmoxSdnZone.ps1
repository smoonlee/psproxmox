function Get-ProxmoxSdnZone {
    <#
    .SYNOPSIS
    Gets Proxmox SDN zones.

    .DESCRIPTION
    Lists software-defined networking zones. A zone defines how virtual networks (VNets) are carried between nodes: Simple (isolated on each node), Vlan, Qinq, Vxlan, or Evpn. With -Pending, zones that were created, changed, or deleted but not yet applied show a PendingState of new, changed, or deleted.

    .PARAMETER Name
    Name of the zone. Wildcards are supported. Defaults to all zones.

    .PARAMETER Type
    Only return zones of this type.

    .PARAMETER Pending
    Include changes that have not been applied with Submit-ProxmoxSdnChange yet, and show their PendingState.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Get-ProxmoxSdnZone

    Lists all SDN zones.

    .EXAMPLE
    Get-ProxmoxSdnZone -Pending | Where-Object PendingState

    Lists zones with changes waiting to be applied.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    [OutputType('PSProxmox.SdnZone')]
    param(
        [Parameter(Position = 0)]
        [SupportsWildcards()]
        [string] $Name = '*',

        [ValidateSet('Simple', 'Vlan', 'Qinq', 'Vxlan', 'Evpn')]
        [string] $Type,

        [switch] $Pending,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection

        $query = @{}
        if ($Type) { $query.type = $Type.ToLowerInvariant() }
        if ($Pending) { $query.pending = 1 }

        Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path '/cluster/sdn/zones' -Query $query |
            Where-Object { $_.zone -like $Name } |
            Sort-Object zone |
            ForEach-Object { ConvertTo-ProxmoxSdnZone -Zone $_ -Connection $resolvedConnection }
    }
}
