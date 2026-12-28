function Set-ProxmoxFirewallOption {
    <#
    .SYNOPSIS
    Changes Proxmox firewall options.

    .DESCRIPTION
    Enables or disables the firewall and changes its settings for the cluster, a node, a VM, or a container. Only the settings you specify change, and a setting that doesn't apply to the chosen level is rejected. For a VM's rules to take effect, the cluster firewall, the VM firewall, and the firewall flag on the VM's network adapter (Set-ProxmoxVMNetworkAdapter -Firewall, or Set-ProxmoxContainerNetworkAdapter -Firewall for containers) must all be enabled. Comparable to Set-NetFirewallProfile.

    .PARAMETER Scope
    Firewall level to work on: Cluster (datacenter-wide rules), Node (rules for the Proxmox host itself), VM, or Container. Defaults to VM when -VMId is given and to Cluster otherwise. Accepted from the pipeline by property name.

    .PARAMETER VMId
    ID of the VM or container whose firewall to use. Accepted from the pipeline by property name, so objects from Get-ProxmoxVM can be piped in. For containers, also pass -Scope Container.

    .PARAMETER Node
    Node the VM or container is on, or the node whose host firewall to use. Defaults to the connection's default node. Not used at cluster level. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .PARAMETER Enabled
    Enable ($true) or disable ($false) the firewall at this level. Enable the cluster firewall only after adding rules that allow your own access to the web interface and SSH, or use the defaults that already allow them from the local network.

    .PARAMETER PolicyIn
    What happens to incoming traffic that no rule matches: Accept, Drop, or Reject. Cluster, VM, and container only.

    .PARAMETER PolicyOut
    What happens to outgoing traffic that no rule matches: Accept, Drop, or Reject. Cluster, VM, and container only.

    .PARAMETER LogLevelIn
    Log level for incoming traffic that hits the default policy: emerg, alert, crit, err, warning, notice, info, debug, or nolog. Node, VM, and container only.

    .PARAMETER LogLevelOut
    Log level for outgoing traffic that hits the default policy. Node, VM, and container only.

    .PARAMETER Dhcp
    Allow DHCP traffic. VM and container only.

    .PARAMETER Ndp
    Allow IPv6 Neighbor Discovery. Node, VM, and container only.

    .PARAMETER RouterAdvertisement
    Allow the guest to send IPv6 router advertisements. VM and container only.

    .PARAMETER MacFilter
    Drop traffic whose source MAC address isn't the adapter's own. VM and container only.

    .PARAMETER IPFilter
    Only allow traffic from the guest's own IP addresses (the ipfilter-net* IP sets, or link-local addresses). VM and container only.

    .PARAMETER Ebtables
    Enable ebtables rules for the whole cluster. Cluster only.

    .PARAMETER Option
    Other Proxmox firewall options to set, as a hashtable of raw option names and values, for example @{ nosmurfs = 1 }.

    .PARAMETER PassThru
    Return the updated options.

    .EXAMPLE
    Set-ProxmoxFirewallOption -VMId 101 -Enabled $true -PolicyIn Drop

    Enables the firewall of VM 101 and drops incoming traffic that no rule allows.

    .EXAMPLE
    Set-ProxmoxFirewallOption -Enabled $true

    Enables the datacenter (cluster) firewall.

    .EXAMPLE
    Set-ProxmoxFirewallOption -Scope Container -VMId 200 -MacFilter $true -IPFilter $true

    Stops container 200 from spoofing MAC or IP addresses.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('PSProxmox.FirewallOption')]
    param(
        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateSet('Cluster', 'Node', 'VM', 'Container')]
        [string] $Scope,

        [Parameter(ValueFromPipelineByPropertyName)]
        [int] $VMId,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string] $Node,

        [Parameter(ValueFromPipelineByPropertyName)]
        [object] $Connection,

        [bool] $Enabled,

        [ValidateSet('Accept', 'Drop', 'Reject')]
        [string] $PolicyIn,

        [ValidateSet('Accept', 'Drop', 'Reject')]
        [string] $PolicyOut,

        [ValidateSet('emerg', 'alert', 'crit', 'err', 'warning', 'notice', 'info', 'debug', 'nolog')]
        [string] $LogLevelIn,

        [ValidateSet('emerg', 'alert', 'crit', 'err', 'warning', 'notice', 'info', 'debug', 'nolog')]
        [string] $LogLevelOut,

        [bool] $Dhcp,

        [bool] $Ndp,

        [bool] $RouterAdvertisement,

        [bool] $MacFilter,

        [bool] $IPFilter,

        [bool] $Ebtables,

        [hashtable] $Option,

        [switch] $PassThru
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $target = Resolve-ProxmoxFirewallPath -Scope $Scope -VMId $VMId -Node $Node -Connection $resolvedConnection

        $settings = [ordered]@{
            Enabled = @{ Key = 'enable'; Scopes = 'Cluster', 'Node', 'VM', 'Container' }
            PolicyIn = @{ Key = 'policy_in'; Scopes = 'Cluster', 'VM', 'Container'; Upper = $true }
            PolicyOut = @{ Key = 'policy_out'; Scopes = 'Cluster', 'VM', 'Container'; Upper = $true }
            LogLevelIn = @{ Key = 'log_level_in'; Scopes = 'Node', 'VM', 'Container' }
            LogLevelOut = @{ Key = 'log_level_out'; Scopes = 'Node', 'VM', 'Container' }
            Dhcp = @{ Key = 'dhcp'; Scopes = 'VM', 'Container' }
            Ndp = @{ Key = 'ndp'; Scopes = 'Node', 'VM', 'Container' }
            RouterAdvertisement = @{ Key = 'radv'; Scopes = 'VM', 'Container' }
            MacFilter = @{ Key = 'macfilter'; Scopes = 'VM', 'Container' }
            IPFilter = @{ Key = 'ipfilter'; Scopes = 'VM', 'Container' }
            Ebtables = @{ Key = 'ebtables'; Scopes = @('Cluster') }
        }

        $body = @{}
        foreach ($parameterName in $settings.Keys) {
            if (-not $PSBoundParameters.ContainsKey($parameterName)) { continue }
            $setting = $settings[$parameterName]
            if ($target.Scope -notin $setting.Scopes) {
                throw "-$parameterName doesn't apply to the $($target.Scope) firewall. It can be used with: $($setting.Scopes -join ', ')."
            }
            $value = $PSBoundParameters[$parameterName]
            if ($setting.Upper) { $value = $value.ToUpperInvariant() }
            $body[$setting.Key] = $value
        }
        if ($Option) {
            foreach ($key in $Option.Keys) { $body[$key] = $Option[$key] }
        }

        if ($body.Count -eq 0) {
            Write-Verbose 'No firewall options were specified; nothing to change.'
        }
        elseif ($PSCmdlet.ShouldProcess("$($target.Path)/options", "Set firewall options ($(@($body.Keys | Sort-Object) -join ', '))")) {
            Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Put -Path "$($target.Path)/options" -Body $body | Out-Null
        }

        if ($PassThru) {
            Get-ProxmoxFirewallOption -Scope $target.Scope -VMId ([int] $target.VMId) -Node $target.Node -Connection $resolvedConnection
        }
    }
}
