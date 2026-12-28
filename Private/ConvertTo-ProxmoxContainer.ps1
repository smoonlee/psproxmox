function ConvertTo-ProxmoxContainer {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object] $Resource,

        [object] $Configuration,

        [object] $Status,

        [object] $Interfaces,

        [Parameter(Mandatory)]
        [object] $Connection
    )

    $config = if ($Configuration) { $Configuration } else { [pscustomobject]@{} }
    $runtime = if ($Status) { $Status } else { $Resource }

    $memoryMB = if ("$($config.memory)" -match '^\d+$') { [long] $config.memory } else { [long] ($runtime.maxmem / 1MB) }
    $swapMB = if ("$($config.swap)" -match '^\d+$') { [long] $config.swap } else { [long] ($runtime.maxswap / 1MB) }

    $statusText = [string] $runtime.status
    $state = if ($statusText) { $statusText.Substring(0, 1).ToUpperInvariant() + $statusText.Substring(1) } else { 'Unknown' }

    $networkAdapters = @(
        $config.PSObject.Properties |
            Where-Object Name -Match '^net\d+$' |
            Sort-Object { [int] ($_.Name -replace '^net', '') } |
            ForEach-Object { ConvertFrom-ProxmoxContainerNetworkAdapter -Name $_.Name -Value $_.Value }
    )

    # Running containers report their addresses directly; no guest agent is needed.
    $ipAddresses = [System.Collections.Generic.List[string]]::new()
    foreach ($adapter in $networkAdapters) {
        $interface = @($Interfaces) | Where-Object { $_ -and $adapter.MacAddress -and $_.hwaddr -eq $adapter.MacAddress } | Select-Object -First 1
        $addresses = @(
            # Newer Proxmox versions return an 'ip-addresses' list like the QEMU guest agent; older ones 'inet'/'inet6'.
            $candidates = if ($interface.PSObject.Properties['ip-addresses']) {
                @($interface.'ip-addresses' | ForEach-Object { $_.'ip-address' })
            }
            else {
                @($interface.inet, $interface.inet6) | ForEach-Object { "$_" -split '\s+' } | Where-Object { $_ } | ForEach-Object { ($_ -split '/')[0] }
            }
            foreach ($address in $candidates) {
                if ($address -and $address -notmatch '^(127\.|169\.254\.|::1$|fe80:)') { [string] $address }
            }
        )
        $addresses = @($addresses | Sort-Object -Stable { $_ -match ':' })
        $adapter.IPAddresses = [string[]] $addresses
        foreach ($address in $addresses) { $ipAddresses.Add($address) }
    }

    $rootDisk = if ($config.rootfs) { "$($config.rootfs)" -split ',' } else { @() }
    $rootSize = [string] (($rootDisk | Where-Object { $_ -like 'size=*' } | Select-Object -First 1) -replace '^size=', '')
    $tags = [string[]] @("$($config.tags)" -split '[;, ]' | Where-Object { $_ })

    [pscustomobject][ordered]@{
        PSTypeName = 'PSProxmox.Container'
        Name = if ($config.hostname) { $config.hostname } else { $Resource.name }
        VMId = [int] $Resource.vmid
        Node = $Resource.node
        State = $state
        CPUUsage = [int] [math]::Round([double] $runtime.cpu * 100, [MidpointRounding]::AwayFromZero)
        ProcessorCount = if ($config.cores) { [int] $config.cores } else { [int] $runtime.cpus }
        MemoryAssigned = if ($statusText -eq 'stopped') { [long] 0 } else { [long] $runtime.mem }
        MemoryStartup = $memoryMB * 1MB
        SwapBytes = $swapMB * 1MB
        Uptime = [timespan]::FromSeconds([double] $runtime.uptime)
        AutomaticStartAction = if ("$($config.onboot)" -eq '1') { 'Start' } else { 'Nothing' }
        Notes = $config.description
        Tags = $tags
        OperatingSystem = $config.ostype
        Unprivileged = "$($config.unprivileged)" -eq '1'
        IsTemplate = "$($config.template)" -eq '1'
        Lock = if ($runtime.lock) { $runtime.lock } else { $config.lock }
        RootDiskStorage = if ($rootDisk) { ($rootDisk[0] -split ':')[0] } else { $null }
        RootDiskSizeBytes = ConvertFrom-ProxmoxSize -Size $rootSize
        IPAddresses = [string[]] $ipAddresses
        NetworkAdapters = $networkAdapters
        Configuration = $Configuration
        Connection = $Connection.Id
    }
}