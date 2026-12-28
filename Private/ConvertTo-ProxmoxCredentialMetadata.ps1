function ConvertTo-ProxmoxCredentialMetadata {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Metadata is a mass noun, as in SecretManagement''s -Metadata parameter.')]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [System.Collections.IDictionary] $BoundParameters,

        [System.Collections.IDictionary] $Existing
    )

    $metadata = @{}
    if ($Existing) {
        foreach ($key in $Existing.Keys) {
            $metadata[$key] = $Existing[$key]
        }
    }

    # SecretManagement metadata supports strings and integers, so the switch is stored as 0/1.
    if ($BoundParameters.ContainsKey('Server')) { $metadata.Server = [string] $BoundParameters.Server }
    if ($BoundParameters.ContainsKey('Port')) { $metadata.Port = [int] $BoundParameters.Port }
    if ($BoundParameters.ContainsKey('DefaultNode')) { $metadata.DefaultNode = [string] $BoundParameters.DefaultNode }
    if ($BoundParameters.ContainsKey('SkipCertificateCheck')) { $metadata.SkipCertificateCheck = [int] [bool] $BoundParameters.SkipCertificateCheck }

    $metadata
}
