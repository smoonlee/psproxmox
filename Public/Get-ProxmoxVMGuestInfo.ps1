function Get-ProxmoxVMGuestInfo {
    <#
    .SYNOPSIS
    Gets information about the operating system inside a Proxmox virtual machine.

    .DESCRIPTION
    Reads the guest's host name, operating system, kernel, architecture, agent version, file systems with their usage, and logged-in users through the QEMU guest agent. Writes an error if the VM isn't running or the agent isn't available. Not every agent supports every query; unsupported ones are left empty.

    .PARAMETER VMId
    ID of the VM. Accepted from the pipeline by property name.

    .PARAMETER Node
    Node the VM is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or its name. Defaults to the default connection. Accepted from the pipeline by property name.

    .EXAMPLE
    Get-ProxmoxVMGuestInfo -VMId 100

    Shows the operating system and host name of VM 100.

    .EXAMPLE
    (Get-ProxmoxVMGuestInfo -VMId 100).FileSystems | Where-Object FreeBytes -LT 5GB

    Finds file systems in VM 100 with less than 5 GB free.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
    [OutputType('PSProxmox.GuestInfo')]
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
        $agentPath = "/nodes/$resolvedNode/qemu/$VMId/agent"

        try {
            $osInfo = (Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "$agentPath/get-osinfo").result
        }
        catch {
            Write-Error -Message "Unable to read guest information from VM $VMId. Make sure it is running with the QEMU guest agent installed and enabled. $($_.Exception.Message)" -TargetObject $VMId -ErrorId 'GuestAgentUnavailable'
            return
        }

        # The remaining calls are best effort: some agents, such as older Windows versions, don't support all of them.
        $optional = {
            param([string] $Command)
            try { (Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "$agentPath/$Command").result }
            catch { Write-Verbose "Guest agent command '$Command' failed for VM $VMId`: $($_.Exception.Message)" }
        }
        $hostName = & $optional 'get-host-name'
        $agentInfo = & $optional 'info'
        $fileSystems = & $optional 'get-fsinfo'
        $users = & $optional 'get-users'

        [pscustomobject][ordered]@{
            PSTypeName = 'PSProxmox.GuestInfo'
            VMId = $VMId
            Node = $resolvedNode
            HostName = $hostName.'host-name'
            OperatingSystem = if ($osInfo.'pretty-name') { $osInfo.'pretty-name' } else { $osInfo.name }
            OSVersion = $osInfo.'version-id'
            KernelRelease = $osInfo.'kernel-release'
            Architecture = $osInfo.machine
            AgentVersion = $agentInfo.version
            FileSystems = @(
                @($fileSystems) | Where-Object { $_ -and $_.mountpoint } | ForEach-Object {
                    $total = if ($null -ne $_.'total-bytes') { [long] $_.'total-bytes' } else { $null }
                    $used = if ($null -ne $_.'used-bytes') { [long] $_.'used-bytes' } else { $null }
                    [pscustomobject][ordered]@{
                        MountPoint = $_.mountpoint
                        Type = $_.type
                        SizeBytes = $total
                        UsedBytes = $used
                        FreeBytes = if ($null -ne $total -and $null -ne $used) { $total - $used } else { $null }
                    }
                }
            )
            Users = [string[]] @(@($users) | Where-Object { $_ } | ForEach-Object { $_.user } | Sort-Object -Unique)
            Connection = $resolvedConnection.Id
        }
    }
}