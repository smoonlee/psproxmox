function Remove-ProxmoxISO {
    <#
    .SYNOPSIS
    Deletes an ISO image from Proxmox storage.

    .DESCRIPTION
    Deletes an ISO image. Asks for confirmation unless -Confirm:$false is used.

    .PARAMETER VolumeId
    Volume ID of the ISO, for example local:iso/old.iso. Accepted from the pipeline by property name, including the volid property of Get-ProxmoxISO output.

    .PARAMETER Node
    Node the storage is on. Defaults to the connection's default node.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Get-ProxmoxISO -Name ubuntu-22 | Remove-ProxmoxISO

    Deletes the Ubuntu 22 ISO images on the local storage.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [Alias('volid')]
        [string] $VolumeId,

        [string] $Node,

        [object] $Connection
    )

    process {
        if ($VolumeId -notmatch '^([^:]+):iso/') {
            throw "'$VolumeId' isn't an ISO volume ID such as local:iso/ubuntu.iso."
        }
        $storage = $Matches[1]

        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection
        if ($PSCmdlet.ShouldProcess("$resolvedNode/$VolumeId", 'Delete ISO')) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Delete -Path "/nodes/$resolvedNode/storage/$storage/content/$([uri]::EscapeDataString($VolumeId))" | Out-Null
        }
    }
}