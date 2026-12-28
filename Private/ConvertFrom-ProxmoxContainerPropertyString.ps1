function ConvertFrom-ProxmoxContainerPropertyString {
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [AllowEmptyString()]
        [string] $Value,

        # Key for a leading segment without '=', such as the volume in 'local-lvm:vm-200-disk-1,mp=/data'.
        [string] $DefaultKey = 'volume'
    )

    $options = [ordered]@{}
    foreach ($segment in $Value -split ',') {
        if (-not $segment) {
            continue
        }
        if ($segment -notmatch '=') {
            $options[$DefaultKey] = $segment
            continue
        }
        $key, $optionValue = $segment -split '=', 2
        $options[$key] = $optionValue
    }

    $options
}
