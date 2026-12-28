function Remove-ProxmoxHAResource {
    <#
    .SYNOPSIS
    Removes a guest from Proxmox high-availability management.

    .DESCRIPTION
    Stops the HA manager from managing a guest. The guest itself keeps running and is not deleted. It is also removed from any HA rules that reference it.

    .PARAMETER Sid
    HA resource ID, for example vm:101. Accepted from the pipeline by property name.

    .PARAMETER VMId
    ID of the guest, used when -Sid is not given. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Remove-ProxmoxHAResource -VMId 101

    Removes VM 101 from HA after confirmation.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Sid,

        [Parameter(ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedSid = Resolve-ProxmoxHASid -Sid $Sid -VMId $VMId

        if ($PSCmdlet.ShouldProcess($resolvedSid, 'Remove guest from Proxmox high availability')) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Delete -Path "/cluster/ha/resources/$([uri]::EscapeDataString($resolvedSid))" | Out-Null
        }
    }
}
