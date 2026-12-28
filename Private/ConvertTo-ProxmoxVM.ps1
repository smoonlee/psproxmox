function ConvertTo-ProxmoxVM {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object] $Resource,

        [object] $Configuration,

        [object] $Status,

        [object] $GuestInterfaces,

        [Parameter(Mandatory)]
        [object] $Connection
    )

    # Configuration and live status are authoritative; the cluster resource entry is only a fallback.
    $config = if ($Configuration) { $Configuration } else { [pscustomobject]@{} }
    $runtime = if ($Status) { $Status } else { $Resource }

    # 'memory' may be a plain number or a property string such as 'current=4096'.
    $memoryMB = if ("$($config.memory)" -match '(\d+)') { [long] $Matches[1] } else { [long] ($runtime.maxmem / 1MB) }
    $balloonMB = if ("$($config.balloon)" -match '^\d+$') { [long] $config.balloon } else { $null }
    $dynamicMemory = $null -ne $balloonMB -and $balloonMB -gt 0 -and $balloonMB -lt $memoryMB

    $processorCount = if ($config.cores -or $config.sockets) {
        [int] ($(if ($config.cores) { $config.cores } else { 1 })) * [int] ($(if ($config.sockets) { $config.sockets } else { 1 }))
    }
    elseif ($runtime.cpus) {
        [int] $runtime.cpus
    }
    else {
        [int] $Resource.maxcpu
    }

    $statusText = [string] $runtime.status
    if ($statusText -eq 'running' -and $runtime.qmpstatus -eq 'paused') {
        $statusText = 'paused'
    }
    $state = if ($statusText) { $statusText.Substring(0, 1).ToUpperInvariant() + $statusText.Substring(1) } else { 'Unknown' }

    $tagSource = if ($Configuration) { $config.tags } else { $Resource.tags }
    $tags = [string[]] @("$tagSource" -split '[;, ]' | Where-Object { $_ })

    $networkAdapters = @(
        $config.PSObject.Properties |
            Where-Object Name -Match '^net\d+$' |
            Sort-Object { [int] ($_.Name -replace '^net', '') } |
            ForEach-Object { ConvertFrom-ProxmoxNetworkAdapter -Name $_.Name -Value $_.Value }
    )

    # Match guest interfaces to the VM's NICs by MAC, like Hyper-V's per-adapter IPAddresses.
    $guestList = if ($GuestInterfaces.result) { $GuestInterfaces.result } else { $GuestInterfaces }
    $ipAddresses = [System.Collections.Generic.List[string]]::new()
    foreach ($adapter in $networkAdapters) {
        $adapterAddresses = @(
            @($guestList) |
                Where-Object { $adapter.MacAddress -and $_.'hardware-address' -eq $adapter.MacAddress } |
                ForEach-Object { $_.'ip-addresses' } |
                Where-Object { $_.'ip-address' -and $_.'ip-address' -notmatch '^(127\.|169\.254\.|::1$|fe80:)' } |
                Sort-Object { if ($_.'ip-address-type' -eq 'ipv4') { 0 } else { 1 } } |
                ForEach-Object { [string] $_.'ip-address' }
        )
        $adapter | Add-Member -NotePropertyName IPAddresses -NotePropertyValue ([string[]] $adapterAddresses)
        foreach ($address in $adapterAddresses) { $ipAddresses.Add($address) }
    }

    $template = if ($Configuration) { $config.template } else { $Resource.template }

    $drives = @(ConvertFrom-ProxmoxDriveConfig -Configuration $config | Sort-Object ControllerType, ControllerLocation)
    $driveParameters = @{ VMId = [int] $Resource.vmid; Node = $Resource.node; Connection = $Connection }
    $hardDrives = @($drives | Where-Object { -not $_.IsDvdDrive -and -not $_.IsCloudInit } | ForEach-Object { ConvertTo-ProxmoxHardDiskDrive -Drive $_ @driveParameters })
    $dvdDrives = @($drives | Where-Object { $_.IsDvdDrive -and -not $_.IsCloudInit } | ForEach-Object { ConvertTo-ProxmoxDvdDrive -Drive $_ @driveParameters })

    [pscustomobject][ordered]@{
        PSTypeName = 'PSProxmox.VM'
        Name = if ($config.name) { $config.name } else { $Resource.name }
        VMId = [int] $Resource.vmid
        Node = $Resource.node
        State = $state
        CPUUsage = [int] [math]::Round([double] $runtime.cpu * 100, [MidpointRounding]::AwayFromZero)
        ProcessorCount = $processorCount
        MemoryAssigned = if ($statusText -eq 'stopped') { [long] 0 } else { [long] $runtime.mem }
        MemoryStartup = $memoryMB * 1MB
        MemoryMinimum = if ($dynamicMemory) { $balloonMB * 1MB } else { $memoryMB * 1MB }
        MemoryMaximum = $memoryMB * 1MB
        DynamicMemoryEnabled = $dynamicMemory
        Uptime = [timespan]::FromSeconds([double] $runtime.uptime)
        AutomaticStartAction = if ("$($config.onboot)" -eq '1') { 'Start' } else { 'Nothing' }
        Notes = $config.description
        Tags = $tags
        Firmware = if ($config.bios -eq 'ovmf') { 'OVMF' } else { 'SeaBIOS' }
        Machine = $config.machine
        OperatingSystem = $config.ostype
        QemuGuestAgent = "$($config.agent)" -match '^(1|enabled=1)'
        IsTemplate = "$template" -eq '1'
        Lock = if ($runtime.lock) { $runtime.lock } else { $config.lock }
        IPAddresses = [string[]] $ipAddresses
        NetworkAdapters = $networkAdapters
        HardDrives = $hardDrives
        DVDDrives = $dvdDrives
        Configuration = $Configuration
        Connection = $Connection.Id
    }
}
