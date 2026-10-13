param()
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
Add-Type -AssemblyName System.IO.Compression

$projectRoot = Split-Path -Parent $PSScriptRoot
$upstreamPath = Join-Path $projectRoot 'upstream\SNKRX'
$runtimePath = Join-Path $upstreamPath 'engine\love'
$variantDir = Join-Path $projectRoot 'dist\variants\snkrx3ds-windows'
$outputDir = Join-Path $variantDir 'app'
$gamePath = Join-Path $outputDir 'SNKRX.love'
$exePath = Join-Path $outputDir 'SNKRX.exe'
$zipPath = Join-Path $variantDir 'snkrx3ds-windows.zip'

New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
if (Test-Path -LiteralPath $gamePath) { Remove-Item -LiteralPath $gamePath }
$game = [System.IO.Compression.ZipFile]::Open($gamePath, [System.IO.Compression.ZipArchiveMode]::Create)
try {
    foreach ($source in (Get-ChildItem -LiteralPath $upstreamPath -Recurse -File)) {
        $relative = $source.FullName.Substring($upstreamPath.Length + 1).Replace('\', '/')
        if ($relative.StartsWith('engine/love/') -or $relative.StartsWith('builds/')) { continue }
        if (-not ($relative.StartsWith('assets/') -or $relative.StartsWith('engine/') -or $source.Extension -eq '.lua' -or $relative -eq 'LICENSE')) { continue }
        if ($relative -eq 'main.lua') { $relative = 'snkrx.lua' }
        [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
            $game, $source.FullName, $relative, [System.IO.Compression.CompressionLevel]::Optimal) | Out-Null
    }
    [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
        $game, (Join-Path $projectRoot 'experiments\desktop\main.lua'), 'main.lua',
        [System.IO.Compression.CompressionLevel]::Optimal) | Out-Null
} finally { $game.Dispose() }

# LOVE's Windows packaging format: runtime EXE followed by the game ZIP.
$output = [System.IO.File]::Create($exePath)
try {
    foreach ($part in @((Join-Path $runtimePath 'love.exe'), $gamePath)) {
        $inputStream = [System.IO.File]::OpenRead($part)
        try { $inputStream.CopyTo($output) } finally { $inputStream.Dispose() }
    }
} finally { $output.Dispose() }

foreach ($library in (Get-ChildItem -LiteralPath $runtimePath -File -Filter '*.dll')) {
    if ($library.Name -in @('luasteam.dll', 'steam_api64.dll')) { continue }
    Copy-Item -LiteralPath $library.FullName -Destination $outputDir -Force
}
Copy-Item -LiteralPath (Join-Path $runtimePath 'license.txt') -Destination (Join-Path $outputDir 'LOVE-license.txt') -Force
Copy-Item -LiteralPath (Join-Path $upstreamPath 'LICENSE') -Destination (Join-Path $outputDir 'SNKRX-LICENSE.txt') -Force
Copy-Item -LiteralPath (Join-Path $projectRoot 'experiments\desktop\README.txt') -Destination $outputDir -Force
Remove-Item -LiteralPath $gamePath
if (Test-Path -LiteralPath $zipPath) { Remove-Item -LiteralPath $zipPath }
[System.IO.Compression.ZipFile]::CreateFromDirectory($outputDir, $zipPath)
Write-Output "Built: $exePath"
Write-Output "Archive: $zipPath"
