function Resolve-ProxmoxFirewallPath {
    [CmdletBinding()]
    param(
        [AllowEmptyString()]
        [string] $Scope,

        [int] $VMId,

        [AllowEmptyString()]
        [string] $Node,

        [AllowEmptyString()]
        [string] $Group,

        [Parameter(Mandatory)]
        [object] $Connection,

        [string[]] $AllowedScope = @('Cluster', 'Node', 'VM', 'Container')
    )

    # Objects piped in from cluster-level output carry VMId $null, which binds as 0; VM IDs start at 100.
    $hasVMId = $VMId -gt 0

    if ($Group) {
        if ($hasVMId) {
            throw '-Group cannot be combined with -VMId. Security groups are defined at cluster level.'
        }
        if ($Scope -and $Scope -ne 'Cluster') {
            throw "-Group cannot be combined with -Scope $Scope. Security groups are defined at cluster level."
        }
        $groupPath = "/cluster/firewall/groups/$([uri]::EscapeDataString($Group))"
        # Security group rules live directly under the group, not under a 'rules' sub-path.
        return [pscustomobject]@{
            Path = $groupPath
            RulesPath = $groupPath
            Scope = 'Cluster'
            VMId = $null
            Node = $null
            Group = $Group
        }
    }

    if (-not $Scope) {
        $Scope = if ($hasVMId) { 'VM' } else { 'Cluster' }
    }

    if ($Scope -notin $AllowedScope) {
        throw "This command doesn't support the $Scope scope. Use one of: $($AllowedScope -join ', ')."
    }

    if ($Scope -in 'Cluster', 'Node' -and $hasVMId) {
        throw "-VMId cannot be used with -Scope $Scope. Use -Scope VM or -Scope Container."
    }
    if ($Scope -in 'VM', 'Container' -and -not $hasVMId) {
        throw "-VMId is required for -Scope $Scope."
    }

    $resolvedNode = $null
    if ($Scope -ne 'Cluster') {
        $resolvedNode = Resolve-ProxmoxNode -Node $Node -Connection $Connection
    }

    $path = switch ($Scope) {
        'Cluster' { '/cluster/firewall' }
        'Node' { "/nodes/$resolvedNode/firewall" }
        'VM' { "/nodes/$resolvedNode/qemu/$VMId/firewall" }
        'Container' { "/nodes/$resolvedNode/lxc/$VMId/firewall" }
    }

    [pscustomobject]@{
        Path = $path
        RulesPath = "$path/rules"
        Scope = $Scope
        VMId = if ($hasVMId) { $VMId } else { $null }
        Node = $resolvedNode
        Group = $null
    }
}
