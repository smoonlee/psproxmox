function Wait-ProxmoxTaskInternal {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object] $Connection,

        [Parameter(Mandatory)]
        [string] $Node,

        [Parameter(Mandatory)]
        [string] $UPID,

        [int] $TimeoutSeconds = 600,

        [int] $PollIntervalSeconds = 2
    )

    $deadline = [datetime]::UtcNow.AddSeconds($TimeoutSeconds)
    do {
        $status = Invoke-ProxmoxApiRequest -Connection $Connection -Method Get -Path "/nodes/$Node/tasks/$UPID/status"
        if ($status.status -eq 'stopped') {
            if ($status.exitstatus -and $status.exitstatus -ne 'OK') {
                throw "Proxmox task $UPID failed with exit status '$($status.exitstatus)'."
            }

            return $status
        }

        Start-Sleep -Seconds $PollIntervalSeconds
    } while ([datetime]::UtcNow -lt $deadline)

    throw "Timed out waiting for Proxmox task $UPID."
}
