function Resolve-ProxmoxHASid {
    [CmdletBinding()]
    param(
        [string] $Sid,

        [int] $VMId,

        [string] $GuestType
    )

    if ($Sid) {
        if ($Sid -notmatch '^((vm|ct):)?\d+$') {
            throw "'$Sid' isn't an HA resource ID such as vm:101 or ct:200."
        }
        return $Sid
    }
    if ($VMId -le 0) {
        throw 'Specify the guest with -VMId or the HA resource with -Sid.'
    }

    # Without a type, Proxmox accepts the bare VMID and looks up whether it is a VM or a container.
    switch ($GuestType) {
        'VM' { "vm:$VMId" }
        'Container' { "ct:$VMId" }
        default { "$VMId" }
    }
}
