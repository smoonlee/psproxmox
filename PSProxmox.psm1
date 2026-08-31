$script:ModuleRoot = $PSScriptRoot
$script:ProxmoxConnections = @{}
$script:DefaultProxmoxConnectionId = $null

$privateFunctions = Get-ChildItem -Path (Join-Path $script:ModuleRoot 'Private') -Filter '*.ps1' -ErrorAction SilentlyContinue
$publicFunctions = Get-ChildItem -Path (Join-Path $script:ModuleRoot 'Public') -Filter '*.ps1' -ErrorAction SilentlyContinue

foreach ($function in @($privateFunctions + $publicFunctions)) {
    . $function.FullName
}

Export-ModuleMember -Function $publicFunctions.BaseName
