function Invoke-ProxmoxVMGuestCommand {
    <#
    .SYNOPSIS
    Runs a program inside a Proxmox virtual machine.

    .DESCRIPTION
    Runs a program inside a running VM through the QEMU guest agent, waits for it to finish, and returns its exit code, standard output, and standard error. It's the Proxmox counterpart of PowerShell Direct (Invoke-Command -VMName). The program is run directly, not through a shell: pass the program and each argument separately, or call a shell such as sh -c or powershell -Command yourself. Requires the guest agent to be installed and enabled, and the VM.GuestAgent.Unrestricted privilege on Proxmox VE 9.

    .PARAMETER VMId
    ID of the VM. Accepted from the pipeline by property name.

    .PARAMETER Command
    Program to run, followed by its arguments, each as a separate string.

    .PARAMETER InputData
    Text to send to the program's standard input.

    .PARAMETER Node
    Node the VM is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or its name. Defaults to the default connection. Accepted from the pipeline by property name.

    .PARAMETER TimeoutSeconds
    Maximum time to wait for the program to finish. Defaults to 60 seconds. The program keeps running after a timeout.

    .EXAMPLE
    Invoke-ProxmoxVMGuestCommand -VMId 100 -Command uname, -a

    Shows the kernel version of a Linux VM.

    .EXAMPLE
    Invoke-ProxmoxVMGuestCommand -VMId 100 -Command sh, -c, 'df -h / && uptime'

    Runs a shell command line in a Linux VM.

    .EXAMPLE
    Invoke-ProxmoxVMGuestCommand -VMId 101 -Command powershell.exe, -NoProfile, -Command, 'Get-Service W32Time'

    Runs PowerShell in a Windows VM.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('PSProxmox.GuestCommandResult')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [Parameter(Mandatory, Position = 0)]
        [string[]] $Command,

        [string] $InputData,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [ValidateRange(1, 86400)]
        [int] $TimeoutSeconds = 60
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        $agentPath = "/nodes/$resolvedNode/qemu/$VMId/agent"

        # The agent runs the program directly, without a shell; pass each argument separately.
        $request = @{ command = @($Command) }
        if ($PSBoundParameters.ContainsKey('InputData')) { $request['input-data'] = $InputData }

        if (-not $PSCmdlet.ShouldProcess("$resolvedNode/$VMId", "Run '$($Command -join ' ')' in the guest")) {
            return
        }

        $started = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path "$agentPath/exec" -JsonBody $request
        $processId = $started.pid
        if (-not $processId) {
            throw "The QEMU guest agent of VM $VMId didn't start the command."
        }

        $deadline = [datetime]::UtcNow.AddSeconds($TimeoutSeconds)
        do {
            $status = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "$agentPath/exec-status" -Query @{ pid = $processId }
            if ("$($status.exited)" -eq '1') {
                return [pscustomobject][ordered]@{
                    PSTypeName = 'PSProxmox.GuestCommandResult'
                    VMId = $VMId
                    Node = $resolvedNode
                    Command = $Command -join ' '
                    ExitCode = if ($null -ne $status.exitcode) { [int] $status.exitcode } else { $null }
                    Output = $status.'out-data'
                    Error = $status.'err-data'
                    Truncated = "$($status.'out-truncated')" -eq '1' -or "$($status.'err-truncated')" -eq '1'
                    Signal = $status.signal
                    Connection = $resolvedConnection.Id
                }
            }
            Start-Sleep -Milliseconds 500
        } while ([datetime]::UtcNow -lt $deadline)

        throw "The command is still running in VM $VMId after $TimeoutSeconds seconds (guest process ID $processId)."
    }
}