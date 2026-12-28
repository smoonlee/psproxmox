function Set-ProxmoxContainer {
    <#
    .SYNOPSIS
    Changes the settings of a Proxmox LXC container.

    .DESCRIPTION
    Changes CPU, memory, swap, host name, notes, start-up behavior, and tags. Only the settings you specify change.

    .PARAMETER VMId
    ID of the container. Accepted from the pipeline by property name, so objects from Get-ProxmoxContainer can be piped in.

    .PARAMETER Node
    Proxmox node the container is on. Defaults to the connection's default node. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER ProcessorCount
    Number of CPU cores.

    .PARAMETER MemoryStartupBytes
    Memory, for example 2GB.

    .PARAMETER SwapBytes
    Swap, for example 1GB.

    .PARAMETER NewName
    New host name for the container.

    .PARAMETER Notes
    Notes for the container. Use an empty string to clear them. Alias: Description.

    .PARAMETER AutomaticStartAction
    Start to start the container when the host starts, or Nothing.

    .PARAMETER Tag
    Proxmox tags, replacing the current ones. Use @() to clear them.

    .PARAMETER PassThru
    Return the updated container.

    .EXAMPLE
    Set-ProxmoxContainer -VMId 200 -ProcessorCount 2 -MemoryStartupBytes 2GB -PassThru

    Gives container 200 two cores and 2 GB of memory.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('PSProxmox.Container')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [ValidateRange(1, 1024)]
        [int] $ProcessorCount,

        [ValidateRange(16MB, 4TB)]
        [long] $MemoryStartupBytes,

        [ValidateRange(0, 4TB)]
        [long] $SwapBytes,

        [ValidateNotNullOrEmpty()]
        [string] $NewName,

        [Alias('Description')]
        [AllowEmptyString()]
        [string] $Notes,

        [ValidateSet('Nothing', 'Start')]
        [string] $AutomaticStartAction,

        [AllowEmptyCollection()]
        [string[]] $Tag,

        [switch] $PassThru
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $resolvedConnection

        $body = @{}
        $delete = [System.Collections.Generic.List[string]]::new()
        if ($PSBoundParameters.ContainsKey('ProcessorCount')) { $body.cores = $ProcessorCount }
        if ($PSBoundParameters.ContainsKey('MemoryStartupBytes')) { $body.memory = ConvertTo-ProxmoxMegabyte -Bytes $MemoryStartupBytes -ParameterName MemoryStartupBytes }
        if ($PSBoundParameters.ContainsKey('SwapBytes')) { $body.swap = ConvertTo-ProxmoxMegabyte -Bytes $SwapBytes -ParameterName SwapBytes }
        if ($PSBoundParameters.ContainsKey('NewName')) { $body.hostname = $NewName }
        if ($PSBoundParameters.ContainsKey('Notes')) {
            if ($Notes) { $body.description = $Notes } else { $delete.Add('description') }
        }
        if ($PSBoundParameters.ContainsKey('AutomaticStartAction')) { $body.onboot = $AutomaticStartAction -eq 'Start' }
        if ($PSBoundParameters.ContainsKey('Tag')) {
            $tags = @($Tag | Where-Object { $_ })
            if ($tags.Count) { $body.tags = $tags -join ';' } else { $delete.Add('tags') }
        }
        if ($delete.Count) { $body.delete = $delete -join ',' }

        if ($body.Count -eq 0) {
            Write-Verbose "No settings were specified for container $VMId; nothing to change."
        }
        elseif ($PSCmdlet.ShouldProcess("$resolvedNode/$VMId", "Set Proxmox container ($(@($body.Keys | Sort-Object) -join ', '))")) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Put -Path "/nodes/$resolvedNode/lxc/$VMId/config" -Body $body | Out-Null
        }

        if ($PassThru) {
            Get-ProxmoxContainer -VMId $VMId -Node $resolvedNode -Connection $resolvedConnection
        }
    }
}