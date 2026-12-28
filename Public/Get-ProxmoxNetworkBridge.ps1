function Get-ProxmoxNetworkBridge {
    <#
    .SYNOPSIS
    Lists the network bridges on a Proxmox node and the guests connected to them.

    .DESCRIPTION
    Lists Linux bridges on a node, such as vmbr0, with the MAC addresses of the VM and container network cards connected to each one, in the MacAddresses and VMNetworkAdapters properties. Proxmox does not report the host's own MAC addresses. Reading guest network cards costs one API call per VM or container on the node.

    .PARAMETER Node
    Node to list bridges on. Defaults to the connection's default node.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Name
    Name of the bridge to return.

    .EXAMPLE
    Get-ProxmoxNetworkBridge -Node pve01

    Lists the bridges on pve01 and the MAC addresses connected to each.

    .EXAMPLE
    (Get-ProxmoxNetworkBridge -Name vmbr0).VMNetworkAdapters

    Shows which VM network cards are on vmbr0, with their VM, MAC address, and VLAN.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    [OutputType('PSProxmox.NetworkBridge')]
    param(
        [string] $Node,

        [object] $Connection,

        [string] $Name
    )

    $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
    $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
    $bridges = @(Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/nodes/$resolvedNode/network" -Query @{ type = 'bridge' })
    if ($Name) {
        $bridges = @($bridges | Where-Object iface -EQ $Name)
    }
    if (-not $bridges.Count) {
        return
    }

    # Proxmox doesn't report host MAC addresses, so list the guest network cards connected to each bridge instead.
    $guests = @(Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path '/cluster/resources' -Query @{ type = 'vm' }) |
        Where-Object { $_.node -eq $resolvedNode -and $_.type -in 'qemu', 'lxc' }

    $guestAdapters = foreach ($guest in $guests) {
        try {
            $config = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/nodes/$resolvedNode/$($guest.type)/$($guest.vmid)/config"
        }
        catch {
            Write-Verbose "Unable to read the network configuration of $($guest.type) $($guest.vmid): $($_.Exception.Message)"
            continue
        }

        foreach ($property in $config.PSObject.Properties | Where-Object Name -Match '^net\d+$' | Sort-Object { [int] ($_.Name -replace '^net', '') }) {
            if ($guest.type -eq 'qemu') {
                $adapter = ConvertFrom-ProxmoxNetworkAdapter -Name $property.Name -Value $property.Value
                $macAddress = $adapter.MacAddress
                $bridge = $adapter.Bridge
                $vlanId = $adapter.VlanId
            }
            else {
                # Container NICs look like 'name=eth0,bridge=vmbr0,hwaddr=BC:24:11:..,tag=20'.
                $options = @{}
                foreach ($segment in "$($property.Value)" -split ',') {
                    $key, $value = $segment -split '=', 2
                    $options[$key] = $value
                }
                $macAddress = $options['hwaddr']
                $bridge = $options['bridge']
                $vlanId = if ($options['tag']) { [int] $options['tag'] } else { $null }
            }

            [pscustomobject][ordered]@{
                PSTypeName = 'PSProxmox.BridgeNetworkAdapter'
                VMId = [int] $guest.vmid
                VMName = if ($config.name) { $config.name } elseif ($config.hostname) { $config.hostname } else { $guest.name }
                GuestType = if ($guest.type -eq 'qemu') { 'VM' } else { 'Container' }
                Name = $property.Name
                MacAddress = $macAddress
                VlanId = $vlanId
                Bridge = $bridge
            }
        }
    }

    foreach ($bridge in $bridges | Sort-Object iface) {
        $connected = @($guestAdapters | Where-Object Bridge -EQ $bridge.iface)
        $bridge.PSObject.TypeNames.Insert(0, 'PSProxmox.NetworkBridge')
        $bridge | Add-Member -NotePropertyName MacAddresses -NotePropertyValue ([string[]] @($connected.MacAddress | Where-Object { $_ })) -Force
        $bridge | Add-Member -NotePropertyName VMNetworkAdapters -NotePropertyValue $connected -Force
        $bridge
    }
}