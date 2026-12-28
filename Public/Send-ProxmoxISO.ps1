function Send-ProxmoxISO {
    <#
    .SYNOPSIS
    Uploads an ISO image from this computer to Proxmox storage.

    .DESCRIPTION
    Uploads a local .iso or .img file to an ISO storage. The image keeps its file name. To have Proxmox download an image from the internet instead, use Save-ProxmoxISO. Requires the Datastore.AllocateTemplate privilege on the storage.

    .PARAMETER Path
    Path of the file to upload. Accepted from the pipeline, including Get-ChildItem output. Alias: FullName.

    .PARAMETER Storage
    Storage to upload to. Defaults to local.

    .PARAMETER Node
    Node to upload to. Defaults to the connection's default node.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Checksum
    Expected checksum of the file. Proxmox verifies it after the upload.

    .PARAMETER ChecksumAlgorithm
    Algorithm of -Checksum: md5, sha1, sha224, sha256 (default), sha384, or sha512.

    .PARAMETER PassThru
    Wait for Proxmox to store the file and return the ISO.

    .PARAMETER Wait
    Wait for Proxmox to store the file and return the task status.

    .PARAMETER TimeoutSeconds
    Maximum time to wait after the upload. Defaults to 3600 seconds.

    .EXAMPLE
    Send-ProxmoxISO -Path .\Win11_English_x64.iso -Storage local -PassThru

    Uploads a Windows 11 ISO to the local storage.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipelineByPropertyName)]
        [Alias('FullName')]
        [string] $Path,

        [string] $Storage = 'local',

        [string] $Node,

        [object] $Connection,

        [string] $Checksum,

        [ValidateSet('md5', 'sha1', 'sha224', 'sha256', 'sha384', 'sha512')]
        [string] $ChecksumAlgorithm = 'sha256',

        [switch] $PassThru,

        [switch] $Wait,

        [int] $TimeoutSeconds = 3600
    )

    process {
        $file = Get-Item -LiteralPath $Path -ErrorAction Stop
        if ($file -isnot [System.IO.FileInfo]) {
            throw "'$Path' isn't a file."
        }
        if ($file.Name -notmatch '\.(iso|img)$') {
            throw "'$($file.Name)' must end in .iso or .img; Proxmox stores ISO images under the name of the uploaded file."
        }

        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection

        # Proxmox reads the content type first, then the file, so 'content' must come before 'filename'.
        $form = [ordered]@{ content = 'iso' }
        if ($Checksum) {
            $form.checksum = $Checksum
            $form['checksum-algorithm'] = $ChecksumAlgorithm
        }
        $form.filename = $file

        $size = '{0:N0} MB' -f ($file.Length / 1MB)
        if ($PSCmdlet.ShouldProcess("$resolvedNode/$Storage", "Upload $($file.Name) ($size)")) {
            $upid = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Post -Path "/nodes/$resolvedNode/storage/$Storage/upload" -Form $form
            $task = $null
            if ($upid -like 'UPID:*' -and ($Wait -or $PassThru)) {
                $task = Wait-ProxmoxTaskInternal -Connection $resolvedConnection -Node $resolvedNode -UPID $upid -TimeoutSeconds $TimeoutSeconds
            }

            if ($PassThru) {
                Get-ProxmoxISO -Node $resolvedNode -Storage $Storage -Connection $resolvedConnection | Where-Object volid -EQ "$Storage`:iso/$($file.Name)"
            }
            elseif ($Wait) {
                $task
            }
            else {
                $upid
            }
        }
    }
}
