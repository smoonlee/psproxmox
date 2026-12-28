function Set-ProxmoxStorage {
    <#
    .SYNOPSIS
    Changes a Proxmox storage definition.

    .DESCRIPTION
    Changes the content types, node restrictions, enabled state, or other settings of a storage definition. Only the settings you specify change. Connection settings such as the server or path of most storage types can't be changed; remove and add the storage instead.

    .PARAMETER Name
    ID of the storage. Accepted from the pipeline by property name (also as Storage), so objects from Get-ProxmoxStorage can be piped in.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Content
    Content types the storage may hold, replacing the current list: images, rootdir, iso, vztmpl, backup, snippets, or import.

    .PARAMETER Nodes
    Nodes the storage is available on, replacing the current list. Use @() to make it available on all nodes.

    .PARAMETER Disabled
    True to disable the storage, false to enable it.

    .PARAMETER Enabled
    True to enable the storage, false to disable it. Can't be used together with -Disabled.

    .PARAMETER Options
    Other storage settings passed to the Proxmox API as they are. A key with a $null value removes that setting.

    .PARAMETER PassThru
    Return the updated storage definition.

    .EXAMPLE
    Set-ProxmoxStorage -Name nas -Content iso, vztmpl, backup

    Lets the nas storage also hold container templates.

    .EXAMPLE
    Set-ProxmoxStorage -Name nas -Enabled $false

    Disables the nas storage, for example during NAS maintenance.

    .EXAMPLE
    Set-ProxmoxStorage -Name pbs -Options @{ 'prune-backups' = 'keep-daily=7,keep-weekly=4' }

    Sets the retention of the pbs storage.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('PSProxmox.StorageConfig')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [Alias('Storage')]
        [string] $Name,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [AllowEmptyCollection()]
        [ValidateSet('images', 'iso', 'vztmpl', 'backup', 'rootdir', 'snippets', 'import')]
        [string[]] $Content,

        [AllowEmptyCollection()]
        [string[]] $Nodes,

        [bool] $Disabled,

        [bool] $Enabled,

        [hashtable] $Options,

        [switch] $PassThru
    )

    process {
        if ($PSBoundParameters.ContainsKey('Disabled') -and $PSBoundParameters.ContainsKey('Enabled')) {
            throw 'Use either -Enabled or -Disabled, not both.'
        }

        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection

        $body = @{}
        $delete = [System.Collections.Generic.List[string]]::new()
        if ($PSBoundParameters.ContainsKey('Content')) {
            $contentTypes = @($Content | Where-Object { $_ } | Select-Object -Unique)
            if ($contentTypes.Count) { $body.content = $contentTypes } else { $delete.Add('content') }
        }
        if ($PSBoundParameters.ContainsKey('Nodes')) {
            $nodeNames = @($Nodes | Where-Object { $_ })
            if ($nodeNames.Count) { $body.nodes = $nodeNames } else { $delete.Add('nodes') }
        }
        if ($PSBoundParameters.ContainsKey('Disabled')) { $body.disable = $Disabled }
        if ($PSBoundParameters.ContainsKey('Enabled')) { $body.disable = -not $Enabled }
        if ($Options) {
            foreach ($key in $Options.Keys) {
                if ($body.ContainsKey($key) -or $delete.Contains($key)) {
                    throw "-Options sets '$key', which is already set by another parameter."
                }
                # A $null value removes the setting from the storage definition.
                if ($null -eq $Options[$key]) { $delete.Add($key) } else { $body[$key] = $Options[$key] }
            }
        }
        if ($delete.Count) { $body.delete = $delete -join ',' }

        $storagePath = "/storage/$([uri]::EscapeDataString($Name))"
        if ($body.Count -eq 0) {
            Write-Verbose "No settings were specified for storage $Name; nothing to change."
        }
        elseif ($PSCmdlet.ShouldProcess($Name, "Set Proxmox storage ($(@($body.Keys | Sort-Object) -join ', '))")) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Put -Path $storagePath -Body $body | Out-Null
        }

        if ($PassThru) {
            $storage = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path $storagePath
            ConvertTo-ProxmoxStorageConfig -InputObject $storage -Connection $resolvedConnection -Name $Name
        }
    }
}
