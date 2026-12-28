function Get-ProxmoxHAResource {
    <#
    .SYNOPSIS
    Gets Proxmox high-availability resources.

    .DESCRIPTION
    Lists the guests managed by the Proxmox HA manager with their requested state and restart and relocation limits. HA resources are the equivalent of clustered VM roles in a Hyper-V failover cluster. Use Get-ProxmoxHAStatus for where they are actually running.

    .PARAMETER VMId
    Only return the resource for this guest. Accepted from the pipeline by property name.

    .PARAMETER GuestType
    Only return VMs or only containers.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Get-ProxmoxHAResource

    Lists all HA-managed guests.

    .EXAMPLE
    Get-ProxmoxVM -Name sql* | Get-ProxmoxHAResource

    Shows the HA settings of the SQL VMs.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    [OutputType('PSProxmox.HAResource')]
    param(
        [Parameter(ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [ValidateSet('VM', 'Container')]
        [string] $GuestType,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection

        $query = @{}
        if ($GuestType) { $query.type = if ($GuestType -eq 'VM') { 'vm' } else { 'ct' } }

        $resources = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path '/cluster/ha/resources' -Query $query |
            ForEach-Object { ConvertTo-ProxmoxHAResource -Resource $_ -Connection $resolvedConnection }
        if ($PSBoundParameters.ContainsKey('VMId')) {
            $resources = $resources | Where-Object VMId -EQ $VMId
        }
        $resources | Sort-Object VMId
    }
}
