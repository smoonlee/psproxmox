function Get-ProxmoxFirewallOption {
    <#
    .SYNOPSIS
    Gets Proxmox firewall options.

    .DESCRIPTION
    Gets the firewall settings of the cluster, a node, a VM, or a container: whether the firewall is enabled, the default policies for traffic that no rule matches, and log levels. The properties depend on the level: cluster options include Ebtables and PolicyForward; node options include Ndp, SmurfFilter, TcpFlagsFilter, Nftables, and ConntrackMax; VM and container options include Dhcp, Ndp, RouterAdvertisement, MacFilter, and IPFilter. Settings that aren't set show the Proxmox default. The Options property holds the raw settings as returned by Proxmox. Comparable to Get-NetFirewallProfile.

    .PARAMETER Scope
    Firewall level to work on: Cluster (datacenter-wide rules), Node (rules for the Proxmox host itself), VM, or Container. Defaults to VM when -VMId is given and to Cluster otherwise. Accepted from the pipeline by property name.

    .PARAMETER VMId
    ID of the VM or container whose firewall to use. Accepted from the pipeline by property name, so objects from Get-ProxmoxVM can be piped in. For containers, also pass -Scope Container.

    .PARAMETER Node
    Node the VM or container is on, or the node whose host firewall to use. Defaults to the connection's default node. Not used at cluster level. Accepted from the pipeline by property name.

    .PARAMETER Connection
    Connection to use: an object from Connect-ProxmoxServer, or the name given with its -Name parameter. Defaults to the default connection.

    .EXAMPLE
    Get-ProxmoxFirewallOption

    Shows whether the datacenter firewall is enabled and its default policies.

    .EXAMPLE
    Get-ProxmoxVM -Name web01 | Get-ProxmoxFirewallOption

    Shows the firewall settings of VM web01.

    .EXAMPLE
    Get-ProxmoxFirewallOption -Scope Node -Node pve02

    Shows the host firewall settings of node pve02.

    .LINK
    https://github.com/smoonlee/psproxmox/blob/main/docs/commands.md
    #>
    [CmdletBinding()]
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
        [object] $Connection
    )

    process {
        $resolvedConnection = Resolve-ProxmoxConnection -Connection $Connection
        $target = Resolve-ProxmoxFirewallPath -Scope $Scope -VMId $VMId -Node $Node -Connection $resolvedConnection
        $options = Invoke-ProxmoxApiRequest -Connection $resolvedConnection -Method Get -Path "$($target.Path)/options"
        if ($null -eq $options) { $options = [pscustomobject]@{} }

        # Unset options use the Proxmox defaults.
        $flag = {
            param([string] $Name, [bool] $Default)
            $value = $options.PSObject.Properties[$Name].Value
            if ($null -eq $value -or "$value" -eq '') { $Default } else { "$value" -eq '1' }
        }
        $text = {
            param([string] $Name, [string] $Default)
            $value = $options.PSObject.Properties[$Name].Value
            if ($null -eq $value -or "$value" -eq '') { $Default } else { "$value" }
        }

        $result = [ordered]@{
            PSTypeName = 'PSProxmox.FirewallOption'
            Scope = $target.Scope
            VMId = $target.VMId
            Node = $target.Node
        }
        switch ($target.Scope) {
            'Cluster' {
                $result.Enabled = & $flag 'enable' $false
                $result.PolicyIn = & $text 'policy_in' 'DROP'
                $result.PolicyOut = & $text 'policy_out' 'ACCEPT'
                $result.PolicyForward = & $text 'policy_forward' 'ACCEPT'
                $result.Ebtables = & $flag 'ebtables' $true
                $result.LogRateLimit = & $text 'log_ratelimit' $null
            }
            'Node' {
                $result.Enabled = & $flag 'enable' $true
                $result.LogLevelIn = & $text 'log_level_in' 'nolog'
                $result.LogLevelOut = & $text 'log_level_out' 'nolog'
                $result.LogLevelForward = & $text 'log_level_forward' 'nolog'
                $result.Ndp = & $flag 'ndp' $true
                $result.SmurfFilter = & $flag 'nosmurfs' $true
                $result.TcpFlagsFilter = & $flag 'tcpflags' $false
                $result.Nftables = & $flag 'nftables' $false
                $result.ConntrackMax = [long] (& $text 'nf_conntrack_max' '262144')
            }
            default {
                $result.Enabled = & $flag 'enable' $false
                $result.PolicyIn = & $text 'policy_in' 'DROP'
                $result.PolicyOut = & $text 'policy_out' 'ACCEPT'
                $result.LogLevelIn = & $text 'log_level_in' 'nolog'
                $result.LogLevelOut = & $text 'log_level_out' 'nolog'
                $result.Dhcp = & $flag 'dhcp' $false
                $result.Ndp = & $flag 'ndp' $true
                $result.RouterAdvertisement = & $flag 'radv' $false
                $result.MacFilter = & $flag 'macfilter' $true
                $result.IPFilter = & $flag 'ipfilter' $false
            }
        }
        $result.Options = $options
        $result.Connection = $resolvedConnection.Id

        [pscustomobject] $result
    }
}
