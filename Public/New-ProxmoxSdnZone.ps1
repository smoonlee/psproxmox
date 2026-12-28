function New-ProxmoxSdnZone {
    <#
    .SYNOPSIS
    Creates a Proxmox SDN zone.

    .DESCRIPTION
    Creates a software-defined networking zone. Vlan and Qinq zones need -Bridge, Qinq also needs -Tag, Vxlan needs -Peers, and Evpn needs -Controller plus a vrf-vxlan value in -Options. The change is pending until you apply it with Submit-ProxmoxSdnChange.

    .PARAMETER Name
    Name of the zone: 2 to 8 lowercase letters and digits, starting with a letter.

    .PARAMETER Type
    Simple, Vlan, Qinq, Vxlan, or Evpn.

    .PARAMETER Bridge
    Linux bridge that carries the zone's VLANs, for example vmbr0. Required for Vlan and Qinq zones.

    .PARAMETER Tag
    Service (outer) VLAN tag of a Qinq zone.

    .PARAMETER Peers
    IP addresses of the nodes that take part in a Vxlan zone.

    .PARAMETER Controller
    Name of the EVPN controller of an Evpn zone.

    .PARAMETER Mtu
    MTU of the VNet bridges in the zone. VXLAN needs 50 bytes less than the physical network, for example 1450.

    .PARAMETER Nodes
    Nodes the zone is deployed on. Defaults to all nodes.

    .PARAMETER Ipam
    IPAM to use for subnets in the zone, for example pve.

    .PARAMETER Options
    Hashtable of extra Proxmox zone settings, sent as is, for example @{ dhcp = 'dnsmasq' } or @{ 'vrf-vxlan' = 10000 }.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER PassThru
    Return the created zone, including its pending state.

    .EXAMPLE
    New-ProxmoxSdnZone -Name lab -Type Vlan -Bridge vmbr0
    Submit-ProxmoxSdnChange -Wait

    Creates a VLAN zone on vmbr0 and applies it.

    .EXAMPLE
    New-ProxmoxSdnZone -Name isolated -Type Simple -Options @{ dhcp = 'dnsmasq' } -Ipam pve

    Creates a simple zone with DHCP, pending until applied.

    .EXAMPLE
    New-ProxmoxSdnZone -Name overlay -Type Vxlan -Peers 10.0.0.11, 10.0.0.12, 10.0.0.13 -Mtu 1450

    Creates a VXLAN zone between three nodes.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('PSProxmox.SdnZone')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [ValidatePattern('^[a-z][a-z0-9]{1,7}$', ErrorMessage = "'{0}' isn't a valid SDN zone name. Use 2 to 8 lowercase letters and digits, starting with a letter.")]
        [string] $Name,

        [Parameter(Mandatory)]
        [ValidateSet('Simple', 'Vlan', 'Qinq', 'Vxlan', 'Evpn')]
        [string] $Type,

        [ValidateNotNullOrEmpty()]
        [string] $Bridge,

        [ValidateRange(1, 4094)]
        [int] $Tag,

        [ValidateNotNullOrEmpty()]
        [string[]] $Peers,

        [ValidateNotNullOrEmpty()]
        [string] $Controller,

        [ValidateRange(576, 65520)]
        [int] $Mtu,

        [ValidateNotNullOrEmpty()]
        [string[]] $Nodes,

        [ValidateNotNullOrEmpty()]
        [string] $Ipam,

        [hashtable] $Options,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [switch] $PassThru
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection

        $body = @{ zone = $Name; type = $Type.ToLowerInvariant() }
        if ($Bridge) { $body.bridge = $Bridge }
        if ($PSBoundParameters.ContainsKey('Tag')) { $body.tag = $Tag }
        if ($Peers) { $body.peers = $Peers }
        if ($Controller) { $body.controller = $Controller }
        if ($PSBoundParameters.ContainsKey('Mtu')) { $body.mtu = $Mtu }
        if ($Nodes) { $body.nodes = $Nodes }
        if ($Ipam) { $body.ipam = $Ipam }
        if ($Options) {
            foreach ($key in $Options.Keys) {
                if ($key -in 'zone', 'type') {
                    throw "Use -Name and -Type instead of '$key' in -Options."
                }
                $body[$key] = $Options[$key]
            }
        }

        switch ($Type) {
            { $_ -in 'Vlan', 'Qinq' } {
                if (-not $body.bridge) { throw "A $Type zone needs -Bridge, the Linux bridge (for example vmbr0) that carries its VLANs." }
            }
            'Qinq' {
                if ($null -eq $body.tag) { throw 'A Qinq zone needs -Tag, the service (outer) VLAN tag.' }
            }
            'Vxlan' {
                if (-not $body.peers) { throw 'A Vxlan zone needs -Peers, the IP addresses of the nodes that take part in it.' }
            }
            'Evpn' {
                if (-not $body.controller) { throw 'An Evpn zone needs -Controller, the name of an existing EVPN controller.' }
                if ($null -eq $body['vrf-vxlan']) { throw "An Evpn zone needs a VRF VXLAN ID; pass it with -Options @{ 'vrf-vxlan' = 10000 }." }
            }
        }

        if ($PSCmdlet.ShouldProcess($Name, "Create $Type SDN zone (pending until Submit-ProxmoxSdnChange)")) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path '/cluster/sdn/zones' -Body $body | Out-Null
            if ($PassThru) {
                Get-ProxmoxSdnZone -Name $Name -Pending -Connection $resolvedConnection
            }
        }
    }
}
