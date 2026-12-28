function Remove-ProxmoxPool {
    <#
    .SYNOPSIS
    Deletes a Proxmox resource pool.

    .DESCRIPTION
    Deletes a resource pool. Proxmox only deletes empty pools, so remove its guests and storage with Remove-ProxmoxPoolMember first. The guests and storage themselves are not affected. Asks for confirmation unless -Confirm:$false is used.

    .PARAMETER Name
    Name of the pool. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Remove-ProxmoxPool -Name web

    Deletes the empty web pool after confirmation.

    .EXAMPLE
    $pool = Get-ProxmoxPool -Name web
    Remove-ProxmoxPoolMember -Name web -VMId $pool.VMIds -Storage $pool.Storages
    Remove-ProxmoxPool -Name web -Confirm:$false

    Empties the web pool and deletes it.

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
        if ($PSCmdlet.ShouldProcess($Name, 'Delete Proxmox resource pool')) {
            try {
                Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Delete -Path '/pools' -Query @{ poolid = $Name } | Out-Null
            }
            catch {
                if ("$_" -match 'not empty') {
                    throw "Pool '$Name' still has members. Proxmox only deletes empty pools; remove its guests and storage with Remove-ProxmoxPoolMember first. $_"
                }
                throw
            }
        }
    }
}
