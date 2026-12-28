function Get-ProxmoxSdnVnet {
    <#
    .SYNOPSIS
    Gets Proxmox SDN VNets.

    .DESCRIPTION
    Lists software-defined networking VNets. Once applied, each VNet appears on every node of its zone as a bridge with the VNet's name, which VMs and containers can be connected to, much like a Hyper-V virtual switch or a VLAN-tagged network.

    .PARAMETER Name
    Name of the VNet. Wildcards are supported. Defaults to all VNets.

    .PARAMETER Zone
    Only return VNets in this zone. Wildcards are supported.

    .PARAMETER Pending
    Include changes that have not been applied with Submit-ProxmoxSdnChange yet, and show their PendingState.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Get-ProxmoxSdnVnet -Zone lab

    Lists the VNets in the lab zone.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    [OutputType('PSProxmox.SdnVnet')]
    param(
        [Parameter(Position = 0)]
        [SupportsWildcards()]
        [string] $Name = '*',

        [SupportsWildcards()]
        [string] $Zone = '*',

        [switch] $Pending,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection

        $query = @{}
        if ($Pending) { $query.pending = 1 }

        Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path '/cluster/sdn/vnets' -Query $query |
            ForEach-Object { ConvertTo-ProxmoxSdnVnet -Vnet $_ -Connection $resolvedConnection } |
            Where-Object { $_.Name -like $Name -and "$($_.Zone)" -like $Zone } |
            Sort-Object Zone, Name
    }
}
