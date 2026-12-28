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
            # Proxmox counts 'WARNINGS: <n>' as success with warnings, not as a failure.
            if ($status.exitstatus -like 'WARNINGS*') {
                Write-Warning "Proxmox task $UPID finished with $($status.exitstatus.ToLowerInvariant()). See its log in the Proxmox web UI."
                return $status
            }
            if ($status.exitstatus -and $status.exitstatus -ne 'OK') {
                throw "Proxmox task $UPID failed with exit status '$($status.exitstatus)'."
            }

            return $status
        }

        Start-Sleep -Seconds $PollIntervalSeconds
    } while ([datetime]::UtcNow -lt $deadline)

    throw "Timed out waiting for Proxmox task $UPID."
}
