function Get-ProxmoxHAStatus {
    <#
    .SYNOPSIS
    Gets the current Proxmox high-availability status.

    .DESCRIPTION
    Returns the live state of the HA stack: cluster quorum, the active HA master, the local resource manager (LRM) of each node, and every managed service with the node it runs on and its current and requested state. Similar to looking at a Hyper-V failover cluster's roles and nodes in Failover Cluster Manager.

    .PARAMETER Type
    Only return entries of these types: Quorum, Master, LRM, or Service.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Get-ProxmoxHAStatus

    Shows quorum, the HA master, node managers, and services.

    .EXAMPLE
    Get-ProxmoxHAStatus -Type Service | Where-Object State -NE started

    Lists HA guests that are not running normally.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    [OutputType('PSProxmox.HAStatus')]
    param(
        [ValidateSet('Quorum', 'Master', 'LRM', 'Service')]
        [string[]] $Type,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection

        foreach ($entry in @(Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path '/cluster/ha/status/current')) {
            $entryType = switch ("$($entry.type)") {
                'quorum' { 'Quorum' }
                'master' { 'Master' }
                'lrm' { 'LRM' }
                'service' { 'Service' }
                default { "$($entry.type)" }
            }
            if ($Type -and $entryType -notin $Type) { continue }

            $vmId = $null
            if ("$($entry.sid)" -match '^(?:vm|ct):(\d+)$') { $vmId = [int] $Matches[1] }

            [pscustomobject][ordered]@{
                PSTypeName = 'PSProxmox.HAStatus'
                Type = $entryType
                Id = $entry.id
                Node = $entry.node
                Status = $entry.status
                State = $entry.state
                Sid = $entry.sid
                VMId = $vmId
                RequestedState = $entry.request_state
                CrmState = $entry.crm_state
                Quorate = if ("$($entry.quorate)" -ne '') { "$($entry.quorate)" -eq '1' } else { $null }
                MaxRestart = if ("$($entry.max_restart)" -ne '') { [int] $entry.max_restart } else { $null }
                MaxRelocate = if ("$($entry.max_relocate)" -ne '') { [int] $entry.max_relocate } else { $null }
                Timestamp = ConvertFrom-ProxmoxEpoch -Value $entry.timestamp
                Connection = $resolvedConnection.Id
            }
        }
    }
}
