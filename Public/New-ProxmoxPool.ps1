function New-ProxmoxPool {
    <#
    .SYNOPSIS
    Creates a Proxmox resource pool.

    .DESCRIPTION
    Creates an empty resource pool. Add guests and storage with Add-ProxmoxPoolMember, then grant roles on /pool/<name> to delegate them.

    .PARAMETER Name
    Name of the new pool. Letters, digits, hyphens, underscores, and periods.

    .PARAMETER Comment
    Description of the pool.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER PassThru
    Return the created pool.

    .EXAMPLE
    New-ProxmoxPool -Name web -Comment 'Web servers' -PassThru

    Creates the web pool and returns it.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('PSProxmox.Pool')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipelineByPropertyName)]
        [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9_.-]*$', ErrorMessage = "'{0}' isn't a valid pool name. Use letters, digits, '-', '_', and '.'.")]
        [string] $Name,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Comment,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [switch] $PassThru
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection

        $body = @{ poolid = $Name }
        if ($Comment) { $body.comment = $Comment }

        if ($PSCmdlet.ShouldProcess($Name, 'Create Proxmox resource pool')) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path '/pools' -Body $body | Out-Null
            if ($PassThru) {
                Get-ProxmoxPool -Name ([WildcardPattern]::Escape($Name)) -Connection $resolvedConnection
            }
        }
    }
}
