function Resolve-ProxmoxNode {
    [CmdletBinding()]
    param(
        [string] $Node,

        [Parameter(Mandatory)]
        [object] $Connection
    )

    if ($Node) {
        return $Node
    }

    if ($Connection.DefaultNode) {
        return $Connection.DefaultNode
    }

    throw 'A Proxmox node is required. Pass -Node or connect with -DefaultNode.'
}
