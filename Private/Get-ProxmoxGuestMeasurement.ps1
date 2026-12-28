function Get-ProxmoxGuestMeasurement {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object] $Connection,

        [Parameter(Mandatory)]
        [string] $Node,

        [Parameter(Mandatory)]
        [int] $VMId,

        [Parameter(Mandatory)]
        [ValidateSet('qemu', 'lxc')]
        [string] $GuestType,

        [Parameter(Mandatory)]
        [string] $Timeframe,

        [Parameter(Mandatory)]
        [string] $Consolidation
    )

    $query = @{ timeframe = $Timeframe.ToLowerInvariant(); cf = if ($Consolidation -eq 'Maximum') { 'MAX' } else { 'AVERAGE' } }
    $raw = @(Invoke-ProxmoxApiRequest -Connection $Connection -Method Get -Path "/nodes/$Node/$GuestType/$VMId/rrddata" -Query $query) |
        Where-Object { $_ -and $_.time } |
        Sort-Object { [long] $_.time }

    $value = {
        param($Sample, [string] $Name)
        $property = $Sample.PSObject.Properties[$Name]
        if ($property -and "$($property.Value)" -match '^-?[\d.]+(e[-+]?\d+)?$') { [double] $property.Value } else { $null }
    }

    $samples = foreach ($sample in $raw) {
        $cpu = & $value $sample 'cpu'
        [pscustomobject][ordered]@{
            PSTypeName = 'PSProxmox.MeasurementSample'
            Time = [DateTimeOffset]::FromUnixTimeSeconds([long] $sample.time).LocalDateTime
            CPUUsage = if ($null -ne $cpu) { [math]::Round($cpu * 100, 1) } else { $null }
            MemoryUsed = & $value $sample 'mem'
            NetworkInBytesPerSecond = & $value $sample 'netin'
            NetworkOutBytesPerSecond = & $value $sample 'netout'
            DiskReadBytesPerSecond = & $value $sample 'diskread'
            DiskWriteBytesPerSecond = & $value $sample 'diskwrite'
        }
    }
    $samples = @($samples)

    # Proxmox reports rates per second; multiply by the sample interval to get totals.
    $interval = if ($raw.Count -gt 1) {
        $gaps = for ($index = 1; $index -lt $raw.Count; $index++) { [long] $raw[$index].time - [long] $raw[$index - 1].time }
        @($gaps | Sort-Object)[[int] ($gaps.Count / 2)]
    }
    else { 60 }

    $stat = {
        param([string] $Property, [string] $Kind)
        $values = @($samples | ForEach-Object { $_.$Property } | Where-Object { $null -ne $_ })
        if (-not $values.Count) { return $null }
        switch ($Kind) {
            'Average' { ($values | Measure-Object -Average).Average }
            'Maximum' { ($values | Measure-Object -Maximum).Maximum }
            'Total' { [long] (($values | Measure-Object -Sum).Sum * $interval) }
        }
    }

    [pscustomobject][ordered]@{
        PSTypeName = 'PSProxmox.Measurement'
        VMId = $VMId
        Node = $Node
        GuestType = if ($GuestType -eq 'qemu') { 'VM' } else { 'Container' }
        Timeframe = $Timeframe
        StartTime = if ($samples.Count) { $samples[0].Time } else { $null }
        EndTime = if ($samples.Count) { $samples[-1].Time } else { $null }
        AverageCPUUsage = if ($null -ne ($average = & $stat 'CPUUsage' 'Average')) { [math]::Round($average, 1) } else { $null }
        MaximumCPUUsage = & $stat 'CPUUsage' 'Maximum'
        AverageMemoryUsed = if ($null -ne ($averageMemory = & $stat 'MemoryUsed' 'Average')) { [long] $averageMemory } else { $null }
        MaximumMemoryUsed = if ($null -ne ($maximumMemory = & $stat 'MemoryUsed' 'Maximum')) { [long] $maximumMemory } else { $null }
        NetworkInBytes = & $stat 'NetworkInBytesPerSecond' 'Total'
        NetworkOutBytes = & $stat 'NetworkOutBytesPerSecond' 'Total'
        DiskReadBytes = & $stat 'DiskReadBytesPerSecond' 'Total'
        DiskWriteBytes = & $stat 'DiskWriteBytesPerSecond' 'Total'
        Samples = $samples
        Connection = $Connection.Id
    }
}