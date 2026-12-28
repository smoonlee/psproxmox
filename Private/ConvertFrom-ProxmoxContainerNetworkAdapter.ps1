function ConvertFrom-ProxmoxContainerNetworkAdapter {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Name,

        [Parameter(Mandatory)]
        [string] $Value,

        [int] $VMId,

        [string] $Node,

        [object] $Connection
    )

    # Container NICs look like 'name=eth0,bridge=vmbr0,hwaddr=BC:24:11:..,ip=dhcp,gw=..,tag=20,firewall=1'.
    $options = ConvertFrom-ProxmoxContainerPropertyString -Value $Value -DefaultKey name

    [pscustomobject][ordered]@{
        PSTypeName = 'PSProxmox.ContainerNetworkAdapter'
        Name = $Name
        Index = [int] ($Name -replace '^net', '')
        InterfaceName = $options['name']
        MacAddress = $options['hwaddr']
        Bridge = $options['bridge']
        VlanId = if ($options['tag']) { [int] $options['tag'] } else { $null }
        IPAddress = $options['ip']
        Gateway = $options['gw']
        IPv6Address = $options['ip6']
        IPv6Gateway = $options['gw6']
        Firewall = $options['firewall'] -eq '1'
        Mtu = if ($options['mtu']) { [int] $options['mtu'] } else { $null }
        RateLimitMbps = if ($options['rate']) { [double] $options['rate'] } else { $null }
        LinkDown = $options['link_down'] -eq '1'
        IPAddresses = [string[]] @()
        VMId = if ($PSBoundParameters.ContainsKey('VMId')) { $VMId } else { $null }
        Node = if ($Node) { $Node } else { $null }
        Connection = if ($Connection) { $Connection.Id } else { $null }
        Raw = $Value
    }
}
