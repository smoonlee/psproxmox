@{
    RootModule = 'PSProxmox.psm1'
    ModuleVersion = '0.2.0'
    GUID = '6c8bb756-55f7-43c1-9c9c-e8f6c9f3b4e1'
    Author = 'smoonlee'
    CompanyName = 'smoonlee'
    Copyright = '(c) smoonlee. All rights reserved.'
    Description = 'PowerShell module for managing Proxmox VE hosts and virtual machines.'
    PowerShellVersion = '7.2'
    CompatiblePSEditions = @('Core')
    FunctionsToExport = @(
        'Add-ProxmoxVMNetworkAdapter',
        'Connect-ProxmoxServer',
        'Disconnect-ProxmoxServer',
        'Get-ProxmoxConnection',
        'Get-ProxmoxCredential',
        'Get-ProxmoxISO',
        'Get-ProxmoxNetworkBridge',
        'Get-ProxmoxNode',
        'Get-ProxmoxStorage',
        'Get-ProxmoxTask',
        'Get-ProxmoxVM',
        'Get-ProxmoxVMNetworkAdapter',
        'New-ProxmoxVM',
        'Remove-ProxmoxCredential',
        'Remove-ProxmoxVM',
        'Remove-ProxmoxVMNetworkAdapter',
        'Restart-ProxmoxVM',
        'Save-ProxmoxCredential',
        'Set-ProxmoxVMNetworkAdapter',
        'Start-ProxmoxVM',
        'Stop-ProxmoxVM',
        'Wait-ProxmoxTask'
    )
    CmdletsToExport = @()
    VariablesToExport = @()
    AliasesToExport = @()
    PrivateData = @{
        PSData = @{
            Tags = @('Proxmox', 'Virtualization', 'PowerShell')
            ProjectUri = 'https://github.com/smoonlee/psproxmox'
            Prerelease = 'preview2'
        }
    }
}
