function Resolve-ProxmoxTaskNode {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $UPID,

        [string] $Node,

        [Parameter(Mandatory)]
        [object] $Connection
    )

    if ($Node) {
        return $Node
    }

    # A UPID names the node that runs the task: UPID:<node>:<pid>:...
    if ($UPID -match '^UPID:([^:]+):') {
        return $Matches[1]
    }

    Resolve-ProxmoxNode -Connection $Connection
}
