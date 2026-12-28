function ConvertTo-ProxmoxSshKeyValue {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string[]] $SshPublicKey
    )

    # Proxmox expects the sshkeys value percent-encoded (it decodes it before validating), one key per line.
    [uri]::EscapeDataString((@($SshPublicKey | ForEach-Object { $_.Trim() } | Where-Object { $_ }) -join "`n"))
}