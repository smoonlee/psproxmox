$script:ModuleRoot = $PSScriptRoot
$script:ProxmoxConnections = @{}
$script:DefaultProxmoxConnectionId = $null

$privateFunctions = @(Get-ChildItem -Path (Join-Path $script:ModuleRoot 'Private') -Filter '*.ps1' -ErrorAction SilentlyContinue)
$publicFunctions = @(Get-ChildItem -Path (Join-Path $script:ModuleRoot 'Public') -Filter '*.ps1' -ErrorAction SilentlyContinue)

if ($publicFunctions.Count -eq 0) {
    throw "No public PSProxmox commands were found. Check that the module package includes the 'Public' directory."
}

foreach ($function in @($privateFunctions + $publicFunctions)) {
    . $function.FullName
}

$publicFunctionNames = @($publicFunctions | ForEach-Object { $_.BaseName })
Export-ModuleMember -Function $publicFunctionNames
