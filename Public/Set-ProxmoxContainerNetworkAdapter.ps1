function Set-ProxmoxContainerNetworkAdapter {
    <#
    .SYNOPSIS
    Changes a network adapter of a Proxmox LXC container.

    .DESCRIPTION
    Changes the settings of an existing network adapter, similar to Hyper-V's Set-VMNetworkAdapter. Only the settings you specify change; everything else, including the MAC address, is kept. (Set-ProxmoxVMNetworkAdapter, by contrast, replaces the whole adapter.) Switching -IPAddress or -IPv6Address to DHCP or manual also removes the matching gateway unless you give one. Use 0 for -VlanId, -Mtu, or -RateLimitMbps, an empty string for the gateways or -IPv6Address, or -Firewall:$false to remove a setting.

    .PARAMETER VMId
    ID of the container. Accepted from the pipeline by property name, so objects from Get-ProxmoxContainer can be piped in.

    .PARAMETER Node
    Proxmox node the container is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Index
    Slot of the network adapter to change, from 0 (net0) to 31 (net31). Accepted from the pipeline by property name.

    .PARAMETER InterfaceName
    Name of the interface inside the container, for example eth1.

    .PARAMETER Bridge
    Bridge to connect the network adapter to, for example vmbr0. Alias: SwitchName.

    .PARAMETER IPAddress
    IPv4 configuration: dhcp, manual (configured inside the container), or an address in CIDR form such as 10.0.0.5/24.

    .PARAMETER Gateway
    IPv4 gateway for a static -IPAddress. Use an empty string to remove it.

    .PARAMETER IPv6Address
    IPv6 configuration: auto (SLAAC), dhcp, manual, or an address in CIDR form such as 2001:db8::5/64. Use an empty string to remove it.

    .PARAMETER IPv6Gateway
    IPv6 gateway for a static -IPv6Address. Use an empty string to remove it.

    .PARAMETER VlanId
    VLAN tag for the network adapter. Use 0 to remove the tag.

    .PARAMETER MacAddress
    New MAC address. If omitted, the current MAC address is kept.

    .PARAMETER Firewall
    Enable the Proxmox firewall on the network adapter, or disable it with -Firewall:$false.

    .PARAMETER Mtu
    MTU of the network adapter. Use 0 to return to the bridge's MTU.

    .PARAMETER RateLimitMbps
    Bandwidth limit of the network adapter, in megabytes per second. Use 0 to remove the limit.

    .PARAMETER PassThru
    Return the updated network adapter.

    .EXAMPLE
    Set-ProxmoxContainerNetworkAdapter -VMId 200 -Index 0 -VlanId 20

    Moves eth0 of container 200 to VLAN 20, keeping its MAC address and IP settings.

    .EXAMPLE
    Get-ProxmoxContainerNetworkAdapter -VMId 200 | Where-Object InterfaceName -EQ eth1 | Set-ProxmoxContainerNetworkAdapter -IPAddress dhcp

    Switches eth1 to DHCP and removes its static gateway.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('PSProxmox.ContainerNetworkAdapter')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateRange(0, 31)]
        [int] $Index,

        [ValidatePattern('^[A-Za-z0-9_.-]{1,15}$')]
        [string] $InterfaceName,

        [Alias('SwitchName')]
        [ValidateNotNullOrEmpty()]
        [string] $Bridge,

        [ValidatePattern('^(dhcp|manual|\d{1,3}(\.\d{1,3}){3}/\d{1,2})$')]
        [string] $IPAddress,

        [AllowEmptyString()]
        [string] $Gateway,

        [AllowEmptyString()]
        [ValidatePattern('^(|auto|dhcp|manual|[0-9A-Fa-f:]+/\d{1,3})$')]
        [string] $IPv6Address,

        [AllowEmptyString()]
        [string] $IPv6Gateway,

        [ValidateRange(0, 4094)]
        [int] $VlanId,

        [ValidatePattern('^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$')]
        [string] $MacAddress,

        [switch] $Firewall,

        [ValidateRange(0, 65535)]
        [int] $Mtu,

        [ValidateRange(0, 1000000)]
        [double] $RateLimitMbps,

        [switch] $PassThru
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        $key = "net$Index"

        $config = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/nodes/$resolvedNode/lxc/$VMId/config"
        if (-not $config.PSObject.Properties[$key]) {
            throw "Container $VMId has no network adapter at $key. Use Add-ProxmoxContainerNetworkAdapter to add one."
        }
        $current = [string] $config.$key

        # Start from the current settings so that anything not specified, including the MAC address, is kept.
        $options = ConvertFrom-ProxmoxContainerPropertyString -Value $current -DefaultKey name
        $changes = [ordered]@{
            InterfaceName = 'name'
            Bridge = 'bridge'
            MacAddress = 'hwaddr'
            IPAddress = 'ip'
            Gateway = 'gw'
            IPv6Address = 'ip6'
            IPv6Gateway = 'gw6'
        }
        foreach ($parameterName in $changes.Keys) {
            if ($PSBoundParameters.ContainsKey($parameterName)) {
                $options[$changes[$parameterName]] = [string] $PSBoundParameters[$parameterName]
            }
        }
        # A gateway only applies to a static address, so drop it when switching to DHCP unless one was given.
        if ($PSBoundParameters.ContainsKey('IPAddress') -and $IPAddress -notmatch '/' -and -not $PSBoundParameters.ContainsKey('Gateway')) { $options['gw'] = $null }
        if ($PSBoundParameters.ContainsKey('IPv6Address') -and $IPv6Address -notmatch '/' -and -not $PSBoundParameters.ContainsKey('IPv6Gateway')) { $options['gw6'] = $null }
        # A value of 0 (or -Firewall:$false) removes the setting.
        if ($PSBoundParameters.ContainsKey('VlanId')) { $options['tag'] = if ($VlanId) { [string] $VlanId } else { $null } }
        if ($PSBoundParameters.ContainsKey('Mtu')) { $options['mtu'] = if ($Mtu) { [string] $Mtu } else { $null } }
        if ($PSBoundParameters.ContainsKey('RateLimitMbps')) { $options['rate'] = if ($RateLimitMbps) { $RateLimitMbps.ToString([cultureinfo]::InvariantCulture) } else { $null } }
        if ($PSBoundParameters.ContainsKey('Firewall')) { $options['firewall'] = if ($Firewall) { '1' } else { $null } }

        $value = ConvertTo-ProxmoxContainerPropertyString -Options $options -DefaultKey ''
        if ($value -eq $current) {
            Write-Verbose "Network adapter $key of container $VMId already has these settings; nothing to change."
        }
        elseif ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId/$key", "Set container network adapter ($value)")) {
            Update-ProxmoxContainerConfig -Connection $resolvedConnection -Node $resolvedNode -VMId $VMId -Body @{ $key = $value } -Confirm:$false
        }

        if ($PassThru) {
            Get-ProxmoxContainerNetworkAdapter -VMId $VMId -Node $resolvedNode -Connection $resolvedConnection | Where-Object Name -EQ $key
        }
    }
}
