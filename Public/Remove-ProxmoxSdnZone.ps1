function Remove-ProxmoxSdnZone {
    <#
    .SYNOPSIS
    Deletes a Proxmox SDN zone.

    .DESCRIPTION
    Deletes a software-defined networking zone. Delete its VNets first. Asks for confirmation unless -Confirm:$false is used. The change is pending until you apply it with Submit-ProxmoxSdnChange.

    .PARAMETER Name
    Name of the zone. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Remove-ProxmoxSdnZone -Name lab
    Submit-ProxmoxSdnChange

    Deletes the lab zone and applies the change.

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
        if ($PSCmdlet.ShouldProcess($Name, 'Delete SDN zone (pending until Submit-ProxmoxSdnChange)')) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Delete -Path "/cluster/sdn/zones/$([uri]::EscapeDataString($Name))" | Out-Null
        }
    }
}
