function Save-ProxmoxISO {
    <#
    .SYNOPSIS
    Downloads an ISO image from a URL onto Proxmox storage.

    .DESCRIPTION
    Has the Proxmox node download an ISO image from an http or https URL straight onto an ISO storage, so it doesn't pass through your computer. Requires the Datastore.AllocateTemplate privilege on the storage and Sys.Audit and Sys.Modify on the node.

    .PARAMETER Uri
    URL to download from.

    .PARAMETER FileName
    Name to save the image as. Defaults to the last part of the URL. Must end in .iso or .img.

    .PARAMETER Storage
    Storage to save to. Defaults to local.

    .PARAMETER Node
    Node that downloads the image. Defaults to the connection's default node.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Checksum
    Expected checksum of the image. Proxmox verifies it after downloading.

    .PARAMETER ChecksumAlgorithm
    Algorithm of -Checksum: md5, sha1, sha224, sha256 (default), sha384, or sha512.

    .PARAMETER SkipCertificateCheck
    Don't validate the certificate of the download server.

    .PARAMETER PassThru
    Wait for the download and return the ISO.

    .PARAMETER Wait
    Wait for the download to finish and return its status.

    .PARAMETER TimeoutSeconds
    Maximum time to wait. Defaults to 3600 seconds.

    .EXAMPLE
    Save-ProxmoxISO -Uri https://fedorapeople.org/groups/virt/virtio-win/direct-downloads/stable-virtio/virtio-win.iso -Storage local -PassThru

    Downloads the VirtIO drivers ISO to the local storage.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory, Position = 0)]
        [uri] $Uri,

        [string] $FileName,

        [string] $Storage = 'local',

        [string] $Node,

        [object] $Connection,

        [string] $Checksum,

        [ValidateSet('md5', 'sha1', 'sha224', 'sha256', 'sha384', 'sha512')]
        [string] $ChecksumAlgorithm = 'sha256',

        [switch] $SkipCertificateCheck,

        [switch] $PassThru,

        [switch] $Wait,

        [int] $TimeoutSeconds = 3600
    )

    if (-not $Uri.IsAbsoluteUri -or $Uri.Scheme -notin 'http', 'https') {
        throw '-Uri must be an http or https URL.'
    }
    $name = if ($FileName) { $FileName } else { [uri]::UnescapeDataString($Uri.Segments[-1]) }
    if ($name -notmatch '\.(iso|img)$') {
        throw "'$name' must end in .iso or .img. Use -FileName to name the file."
    }

    $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
    $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection

    $body = @{ url = $Uri.AbsoluteUri; content = 'iso'; filename = $name }
    if ($Checksum) {
        $body.checksum = $Checksum
        $body['checksum-algorithm'] = $ChecksumAlgorithm
    }
    if ($SkipCertificateCheck) {
        $body['verify-certificates'] = $false
    }

    if ($PSCmdlet.ShouldProcess("$resolvedNode/$Storage", "Download $($Uri.AbsoluteUri) as $name")) {
        $upid = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path "/nodes/$resolvedNode/storage/$Storage/download-url" -Body $body
        $task = $null
        if ($upid -and ($Wait -or $PassThru)) {
            $task = Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $resolvedNode -UPID $upid -TimeoutSeconds $TimeoutSeconds
        }

        if ($PassThru) {
            Get-ProxmoxISO -Node $resolvedNode -Storage $Storage -Connection $resolvedConnection | Where-Object volid -EQ "$Storage`:iso/$name"
        }
        elseif ($Wait) {
            $task
        }
        else {
            $upid
        }
    }
}