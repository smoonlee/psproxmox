function Get-ProxmoxVMNetworkAdapter {
    <#
    .SYNOPSIS
    Gets the network cards of a Proxmox virtual machine.

    .DESCRIPTION
    Returns one object per network card (net0, net1, ...) with its model, MAC address, bridge, VLAN, and other settings.

    .PARAMETER VMId
    ID of the virtual machine. Accepted from the pipeline by property name, so objects from Get-ProxmoxVM and similar commands can be piped in.

    .PARAMETER Node
    Proxmox node the VM is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Get-ProxmoxVM | Get-ProxmoxVMNetworkAdapter | Where-Object VlanId -EQ 20

    Finds network cards on VLAN 20 across all VMs.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        $config = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "/nodes/$resolvedNode/qemu/$VMId/config"

        foreach ($property in $config.PSObject.Properties | Where-Object Name -Match '^net\d+$') {
            ConvertFrom-ProxmoxNetworkAdapter -Name $property.Name -Value $property.Value
        }
    }
}
