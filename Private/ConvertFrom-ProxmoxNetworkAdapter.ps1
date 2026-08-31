function ConvertFrom-ProxmoxNetworkAdapter {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Name,

        [Parameter(Mandatory)]
        [string] $Value
    )

    $segments = $Value -split ','
    $first = $segments[0]
    $model = $first
    $mac = $null
    if ($first -match '=') {
        $model, $mac = $first -split '=', 2
    }

    $properties = [ordered]@{
        PSTypeName = 'PSProxmox.VMNetworkAdapter'
        Name = $Name
        Model = $model
        MacAddress = $mac
        Bridge = $null
        VlanId = $null
        Firewall = $false
        Mtu = $null
        RateLimitMbps = $null
        Trunks = $null
        LinkDown = $false
        Raw = $Value
    }

    foreach ($segment in $segments | Select-Object -Skip 1) {
        $key, $segmentValue = $segment -split '=', 2
        switch ($key) {
            'bridge' { $properties.Bridge = $segmentValue }
            'tag' { $properties.VlanId = [int]$segmentValue }
            'firewall' { $properties.Firewall = $segmentValue -eq '1' }
            'mtu' { $properties.Mtu = [int]$segmentValue }
            'rate' { $properties.RateLimitMbps = [double]$segmentValue }
            'trunks' { $properties.Trunks = [int[]]($segmentValue -split ';') }
            'link_down' { $properties.LinkDown = $segmentValue -eq '1' }
        }
    }

    [pscustomobject]$properties
}
