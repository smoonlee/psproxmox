function Set-ProxmoxHAResource {
    <#
    .SYNOPSIS
    Changes the settings of a Proxmox high-availability resource.

    .DESCRIPTION
    Changes the requested state, restart and relocation limits, failback, or comment of an HA resource. Only the settings you specify change. Setting -State Stopped is how you shut down an HA-managed guest; stopping it directly makes HA start it again.

    .PARAMETER Sid
    HA resource ID, for example vm:101 or ct:200. Accepted from the pipeline by property name.

    .PARAMETER VMId
    ID of the guest, used when -Sid is not given. Accepted from the pipeline by property name.

    .PARAMETER State
    Requested state: Started (keep running), Stopped (keep stopped but managed), Disabled (stopped and not recovered), or Ignored (not managed by HA for now).

    .PARAMETER MaxRestart
    How many times HA tries to restart the guest on the same node after a failed start. Proxmox's default is 1.

    .PARAMETER MaxRelocate
    How many times HA tries to move the guest to another node after failed restarts. Proxmox's default is 1.

    .PARAMETER Failback
    Whether the guest moves back to its preferred node (from node affinity rules) when that node comes back. Proxmox's default is $true.

    .PARAMETER Comment
    Description of the resource. Use an empty string to clear it.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER PassThru
    Return the updated HA resource.

    .EXAMPLE
    Set-ProxmoxHAResource -VMId 101 -State Stopped

    Asks HA to shut down VM 101 and keep it off.

    .EXAMPLE
    Get-ProxmoxHAResource | Set-ProxmoxHAResource -MaxRelocate 2

    Allows every HA resource two relocation attempts.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('PSProxmox.HAResource')]
    param(
        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Sid,

        [Parameter(ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [ValidateSet('Started', 'Stopped', 'Disabled', 'Ignored')]
        [string] $State,

        [ValidateRange(0, 10)]
        [int] $MaxRestart,

        [ValidateRange(0, 10)]
        [int] $MaxRelocate,

        [bool] $Failback,

        [AllowEmptyString()]
        [string] $Comment,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [switch] $PassThru
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedSid = Resolve-ProxmoxHASid -Sid $Sid -VMId $VMId

        $body = @{}
        $delete = [System.Collections.Generic.List[string]]::new()
        if ($PSBoundParameters.ContainsKey('State')) { $body.state = $State.ToLowerInvariant() }
        if ($PSBoundParameters.ContainsKey('MaxRestart')) { $body.max_restart = $MaxRestart }
        if ($PSBoundParameters.ContainsKey('MaxRelocate')) { $body.max_relocate = $MaxRelocate }
        if ($PSBoundParameters.ContainsKey('Failback')) { $body.failback = $Failback }
        if ($PSBoundParameters.ContainsKey('Comment')) {
            if ($Comment) { $body.comment = $Comment } else { $delete.Add('comment') }
        }
        if ($delete.Count) { $body.delete = $delete -join ',' }

        if ($body.Count -eq 0) {
            Write-Verbose "No settings were specified for HA resource $resolvedSid; nothing to change."
        }
        elseif ($PSCmdlet.ShouldProcess($resolvedSid, "Set Proxmox HA resource ($(@($body.Keys | Sort-Object) -join ', '))")) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Put -Path "/cluster/ha/resources/$([uri]::EscapeDataString($resolvedSid))" -Body $body | Out-Null
        }

        if ($PassThru) {
            $vmIdText = ($resolvedSid -split ':')[-1]
            Get-ProxmoxHAResource -VMId ([int] $vmIdText) -Connection $resolvedConnection
        }
    }
}
