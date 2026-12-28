function Remove-ProxmoxSdnVnet {
    <#
    .SYNOPSIS
    Deletes a Proxmox SDN VNet.

    .DESCRIPTION
    Deletes a virtual network. Disconnect guests from it first. Asks for confirmation unless -Confirm:$false is used. The change is pending until you apply it with Submit-ProxmoxSdnChange.

    .PARAMETER Name
    Name of the VNet. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Get-ProxmoxSdnVnet -Zone lab | Remove-ProxmoxSdnVnet -Confirm:$false

    Deletes every VNet in the lab zone; apply with Submit-ProxmoxSdnChange.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipelineByPropertyName)]
        [ValidateNotNullOrEmpty()]
        [string] $Name,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        if ($PSCmdlet.ShouldProcess($Name, 'Delete SDN VNet (pending until Submit-ProxmoxSdnChange)')) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Delete -Path "/cluster/sdn/vnets/$([uri]::EscapeDataString($Name))" | Out-Null
        }
    }
}
