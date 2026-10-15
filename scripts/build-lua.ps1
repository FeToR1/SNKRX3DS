param([switch]$Azahar, [switch]$Original, [ValidateSet('Legacy', 'New')][string]$UI = 'New',
    [switch]$Native, [string]$CustomRuntime, [ValidatePattern('^[a-z0-9_-]+$')][string]$OutputName,
    [ValidateSet('Auto','Lua','Native')][string]$NativeMath = 'Auto',
    [ValidateSet('Auto','Off','Objects','Graphics','Batch','Both','BothBatch')][string]$Perf6 = 'Auto',
    [ValidateSet('On','Off')][string]$Optimizations = 'On')
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem

$projectRoot = Split-Path -Parent $PSScriptRoot
$runtimeDir = Join-Path $projectRoot '.tools\lovepotion-3.0.2'
$archivePath = Join-Path $runtimeDir 'runtime.zip'
$runtimePath = Join-Path $runtimeDir 'lovepotion.3dsx'
$gameName = if ($Optimizations -eq 'Off') { 'snkrx3ds-game-unoptimized' }
    elseif (-not $Native -and -not $CustomRuntime) { 'snkrx3ds-game-stock' }
    else { 'snkrx3ds-game' }
$targetName = if ($OutputName) { $OutputName }
    elseif (-not $Original) { 'snkrx3ds-lua' }
    elseif ($UI -eq 'Legacy') { "$gameName-legacy" }
    else { $gameName }
$isRelease = $Original -and $Native -and $UI -eq 'New' -and $targetName -eq 'snkrx3ds-game' -and
    -not $CustomRuntime -and $NativeMath -eq 'Auto' -and $Perf6 -eq 'Auto' -and $Optimizations -eq 'On'
$variantPath = if ($isRelease) { 'release' } else { "variants\$targetName" }
$outputDir = Join-Path $projectRoot "dist\$variantPath"
$runtimeUrl = 'https://github.com/lovebrew/lovepotion/releases/download/3.0.2/Nintendo.3DS-8c7140b.zip'
$expectedHash = 'eb25e6f8d6e7a40bfee29a619f07faab4f7296a4bdbdaa8f14d7a8aa0912b132'

function Publish-BuildOutputs([string]$PackageDir, [string]$OutputDir, [string[]]$Names) {
    $replaced = [System.Collections.Generic.List[string]]::new()
    try {
        foreach ($name in $Names) {
            $staged = Join-Path $PackageDir $name
            $destination = Join-Path $OutputDir $name
            if ([System.IO.File]::Exists($destination)) {
                $backup = Join-Path $PackageDir ($name + '.previous')
                [System.IO.File]::Replace($staged, $destination, $backup)
            } else {
                [System.IO.File]::Move($staged, $destination)
            }
            $replaced.Add($name)
        }
    } catch {
        $publishError = $_
        $failedDestination = $destination
        $restoreErrors = @()
        for ($i = $replaced.Count - 1; $i -ge 0; $i--) {
            $name = $replaced[$i]
            $backup = Join-Path $PackageDir ($name + '.previous')
            $destination = Join-Path $OutputDir $name
            try {
                if ([System.IO.File]::Exists($backup)) {
                    [System.IO.File]::Replace($backup, $destination, [NullString]::Value)
                } else {
                    [System.IO.File]::Delete($destination)
                }
            } catch {
                $restoreErrors += "$destination ($($_.Exception.Message))"
            }
        }
        if ($restoreErrors) {
            throw "Could not publish $failedDestination. $($publishError.Exception.Message) Failed to restore $($restoreErrors -join ', '). Recovery files are in $PackageDir."
        }
        throw "Could not publish $failedDestination. $($publishError.Exception.Message)"
    }
}

# Serialize packaging while using the shared runtime and texture caches.
New-Item -ItemType Directory -Path $runtimeDir, $outputDir -Force | Out-Null
$lockPath = Join-Path $runtimeDir 'package.lock'
$packagingLock = [System.IO.File]::Open($lockPath, [System.IO.FileMode]::OpenOrCreate,
    [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None)
$packageDir = Join-Path $outputDir ('.package-' + [Guid]::NewGuid().ToString('N'))
$published = $false
try {
    New-Item -ItemType Directory -Path $packageDir | Out-Null
    $runtimeArchive = $archivePath
    if (-not (Test-Path -LiteralPath $archivePath)) {
        $runtimeArchive = Join-Path $packageDir 'runtime.zip'
        Write-Output 'Downloading LOVE Potion 3.0.2 (Nintendo 3DS)...'
        Invoke-WebRequest -Uri $runtimeUrl -OutFile $runtimeArchive -UseBasicParsing
    }
    if ((Get-FileHash -LiteralPath $runtimeArchive -Algorithm SHA256).Hash.ToLowerInvariant() -ne $expectedHash) {
        throw "LOVE Potion archive checksum mismatch: $runtimeArchive"
    }
    if ($runtimeArchive -ne $archivePath) { Move-Item -LiteralPath $runtimeArchive -Destination $archivePath }

    # Always extract the executable from the verified archive.
    $archive = [System.IO.Compression.ZipFile]::OpenRead($archivePath)
    try {
        $entry = $archive.GetEntry('lovepotion.3dsx')
        if ($null -eq $entry) { throw 'lovepotion.3dsx is missing in the runtime archive.' }
        [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $runtimePath, $true)
    } finally { $archive.Dispose() }

    if ($Native -and -not $CustomRuntime) {
        $runtimeBuild = if ($Optimizations -eq 'Off') { 'lovepotion-luajit-build-unoptimized' } else { 'lovepotion-luajit-build' }
        $CustomRuntime = Join-Path $projectRoot ('.tools\' + $runtimeBuild + '\lovepotion.3dsx')
    }
    if ($CustomRuntime) {
        $runtimePath = (Resolve-Path -LiteralPath $CustomRuntime).Path
        if ($Native -and -not [System.Text.Encoding]::ASCII.GetString([System.IO.File]::ReadAllBytes($runtimePath)).Contains('snkrx_native')) {
            throw 'The selected runtime does not contain the optional SNKRX native module.'
        }
    }
    $usesLuaJIT = [System.Text.Encoding]::ASCII.GetString([System.IO.File]::ReadAllBytes($runtimePath)).Contains('LuaJIT')
    $useNativeMath = $NativeMath -eq 'Native' -or ($NativeMath -eq 'Auto' -and -not $usesLuaJIT)
    $hasPerf6 = [System.Text.Encoding]::ASCII.GetString([System.IO.File]::ReadAllBytes($runtimePath)).Contains('p6_pool')
    if ($Perf6 -eq 'Auto') { $Perf6 = if ($Original -and $Native -and $hasPerf6) { 'BothBatch' } else { 'Off' } }
    if ($Optimizations -eq 'Off') { $Perf6 = 'Off'; $useNativeMath = $false }
    if ($Perf6 -ne 'Off' -and (-not $Native -or -not [System.Text.Encoding]::ASCII.GetString([System.IO.File]::ReadAllBytes($runtimePath)).Contains('p6_pool'))) {
        throw 'PERF6 requires -Native and a runtime built with the PERF6 module.'
    }

    $provenanceRuntime = $runtimePath
    if ($Azahar) {
        $patchedDir = Join-Path $runtimeDir $variantPath
        New-Item -ItemType Directory -Path $patchedDir -Force | Out-Null
        $patchedPath = Join-Path $patchedDir 'runtime-azahar.3dsx'
        $sdPath = if ($Original) { 'sdmc:/snkrx3ds-game.3dsx' } else { 'sdmc:/lovepotion.3dsx' }
        & (Join-Path $PSScriptRoot 'patch-lovepotion-azahar.ps1') -InputPath $runtimePath -OutputPath $patchedPath -ApplicationPath $sdPath
        $runtimePath = $patchedPath
    }

    $archiveName = $targetName + '.love'
    $binaryName = if ($Azahar) { $targetName + '-azahar.3dsx' } else { $targetName + '.3dsx' }
    $gamePath = Join-Path $packageDir $archiveName
    $outputPath = Join-Path $packageDir $binaryName

    $game = [System.IO.Compression.ZipFile]::Open($gamePath, [System.IO.Compression.ZipArchiveMode]::Create)
    try {
        $sourceFolder = if ($Original) { 'port' } else { 'experiments\lua' }
        $files = if ($Original) { @('conf.lua', 'main.lua', 'compat.lua', 'profile.lua', 'metrics.lua', 'ui.lua', 'design.lua', 'audio.lua', 'native_bridge.lua', 'optimizations.lua', 'stat_curves.lua', 'enemy_grid.lua','perf6.lua') } else { @('conf.lua', 'main.lua', 'scene.lua') }
        foreach ($fileName in $files) {
            $sourcePath = Join-Path $projectRoot ($sourceFolder + '\' + $fileName)
            [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
                $game, $sourcePath, $fileName, [System.IO.Compression.CompressionLevel]::Optimal) | Out-Null
        }
        if ($Original) {
            $config = $game.CreateEntry('port_config.lua')
            $configWriter = New-Object System.IO.StreamWriter($config.Open(), (New-Object System.Text.UTF8Encoding($false)))
            $nativeValue = if ($Native) { 'true' } else { 'false' }
            $mathValue = if ($useNativeMath) { 'true' } else { 'false' }
            $optimizationValue = ($Optimizations -eq 'On').ToString().ToLowerInvariant()
            try { $configWriter.Write("return {ui = '$UI', native = $nativeValue, native_math = $mathValue, optimizations = $optimizationValue}`n") } finally { $configWriter.Dispose() }
            $objectsValue = ($Perf6 -in @('Objects','Both','BothBatch')).ToString().ToLowerInvariant()
            $graphicsValue = ($Perf6 -in @('Graphics','Batch','Both','BothBatch')).ToString().ToLowerInvariant()
            $batchValue = ($Perf6 -in @('Batch','BothBatch')).ToString().ToLowerInvariant()
            $perfEntry = $game.CreateEntry('perf6_config.lua')
            $perfWriter = New-Object System.IO.StreamWriter($perfEntry.Open(), (New-Object System.Text.UTF8Encoding($false)))
            try { $perfWriter.Write("return {objects=$objectsValue,graphics=$graphicsValue,batch=$batchValue}`n") } finally { $perfWriter.Dispose() }
            $upstreamPath = Join-Path $projectRoot 'upstream\SNKRX'
            foreach ($source in (Get-ChildItem -LiteralPath $upstreamPath -Recurse -File -Filter '*.lua')) {
                $relative = $source.FullName.Substring($upstreamPath.Length + 1).Replace('\', '/')
                if ($relative -eq 'conf.lua') { continue }
                if ($relative -eq 'main.lua') { $relative = 'snkrx.lua' }
                if ($Optimizations -eq 'On' -and $relative -eq 'engine/game/gameobject.lua') {
                    $sourceText = & (Join-Path $PSScriptRoot 'patch-game-physics.ps1') -SourceText ([System.IO.File]::ReadAllText($source.FullName))
                    $entry = $game.CreateEntry($relative, [System.IO.Compression.CompressionLevel]::Optimal)
                    $writer = New-Object System.IO.StreamWriter($entry.Open(), (New-Object System.Text.UTF8Encoding($false)))
                    try { $writer.Write($sourceText) } finally { $writer.Dispose() }
                    continue
                }
                if ($Optimizations -eq 'On' -and $relative -eq 'objects.lua') {
                    $sourceText = & (Join-Path $PSScriptRoot 'patch-game-stats.ps1') -SourceText ([System.IO.File]::ReadAllText($source.FullName))
                    $entry = $game.CreateEntry($relative, [System.IO.Compression.CompressionLevel]::Optimal)
                    $writer = New-Object System.IO.StreamWriter($entry.Open(), (New-Object System.Text.UTF8Encoding($false)))
                    try { $writer.Write($sourceText) } finally { $writer.Dispose() }
                    continue
                }
                if ($Optimizations -eq 'On' -and $relative -eq 'player.lua') {
                    $sourceText = [System.IO.File]::ReadAllText($source.FullName)
                    $start = '    local target_distance = 10.4*(self.follower_index or 0)'
                    $finish = '    if p then'
                    $startIndex = $sourceText.IndexOf($start)
                    $finishIndex = $sourceText.IndexOf($finish, $startIndex)
                    if ($startIndex -lt 0 -or $finishIndex -lt 0 -or $sourceText.LastIndexOf($start) -ne $startIndex) {
                        throw 'Upstream follower movement changed; review the shared history lookup.'
                    }
                    $originalLookup = $sourceText.Substring($startIndex, $finishIndex - $startIndex)
                    if (-not $originalLookup.Contains('p = self.parent.previous_positions[i-1]')) {
                        throw 'Upstream follower point selection changed; review the optimization.'
                    }
                    $sourceText = $sourceText.Substring(0, $startIndex) +
                        "    local p = require('optimizations').followPoint(self.parent, 10.4*(self.follower_index or 0))`n`n" +
                        $sourceText.Substring($finishIndex)
                    $entry = $game.CreateEntry($relative, [System.IO.Compression.CompressionLevel]::Optimal)
                    $writer = New-Object System.IO.StreamWriter($entry.Open(), (New-Object System.Text.UTF8Encoding($false)))
                    try { $writer.Write($sourceText) } finally { $writer.Dispose() }
                    continue
                }
                if ($Optimizations -eq 'On' -and $relative -eq 'engine/game/group.lua') {
                    $sourceText = & (Join-Path $PSScriptRoot 'patch-game-group.ps1') -SourceText ([System.IO.File]::ReadAllText($source.FullName))
                    $entry = $game.CreateEntry($relative, [System.IO.Compression.CompressionLevel]::Optimal)
                    $writer = New-Object System.IO.StreamWriter($entry.Open(), (New-Object System.Text.UTF8Encoding($false)))
                    try { $writer.Write($sourceText) } finally { $writer.Dispose() }
                    continue
                }
                if ($Optimizations -eq 'Off' -and $relative -eq 'engine/game/group.lua') {
                    $sourceText = & (Join-Path $PSScriptRoot 'patch-game-group-compat.ps1') -SourceText ([System.IO.File]::ReadAllText($source.FullName))
                    $entry = $game.CreateEntry($relative, [System.IO.Compression.CompressionLevel]::Optimal)
                    $writer = New-Object System.IO.StreamWriter($entry.Open(), (New-Object System.Text.UTF8Encoding($false)))
                    try { $writer.Write($sourceText) } finally { $writer.Dispose() }
                    continue
                }
                [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
                    $game, $source.FullName, $relative, [System.IO.Compression.CompressionLevel]::Optimal) | Out-Null
            }
            [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
                $game, (Join-Path $upstreamPath 'LICENSE'), 'SNKRX-LICENSE',
                [System.IO.Compression.CompressionLevel]::Optimal) | Out-Null
            [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
                $game, (Join-Path $upstreamPath 'README.md'), 'SNKRX-README.md',
                [System.IO.Compression.CompressionLevel]::Optimal) | Out-Null
            $textureDir = Join-Path $projectRoot '.tools\game-textures'
            New-Item -ItemType Directory -Path $textureDir -Force | Out-Null
            $tex3ds = 'C:\devkitPro\tools\bin\tex3ds.exe'
            if (-not (Test-Path -LiteralPath $tex3ds)) { throw 'tex3ds is required to convert original images. Install devkitPro 3ds-dev.' }
            $imageSizes = New-Object System.Text.StringBuilder
            [void]$imageSizes.AppendLine('return {')
            foreach ($image in (Get-ChildItem -LiteralPath (Join-Path $upstreamPath 'assets\images') -File -Filter '*.png')) {
                $png = [System.IO.File]::ReadAllBytes($image.FullName)
                $imageWidth = [uint32]($png[16] * 16777216 + $png[17] * 65536 + $png[18] * 256 + $png[19])
                $imageHeight = [uint32]($png[20] * 16777216 + $png[21] * 65536 + $png[22] * 256 + $png[23])
                [void]$imageSizes.AppendLine(('  ["' + $image.BaseName + '"] = {' + $imageWidth + ', ' + $imageHeight + '},'))
                $texture = Join-Path $textureDir ($image.BaseName + '.t3x')
                if (-not (Test-Path -LiteralPath $texture) -or (Get-Item -LiteralPath $texture).LastWriteTimeUtc -lt $image.LastWriteTimeUtc) {
                    $stagedTexture = Join-Path $packageDir ($image.BaseName + '.t3x')
                    & $tex3ds -f rgba8888 -z auto -o $stagedTexture $image.FullName
                    if ($LASTEXITCODE -ne 0) { throw "Texture conversion failed: $($image.Name)" }
                    Move-Item -LiteralPath $stagedTexture -Destination $texture -Force
                }
                [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
                    $game, $texture, ('assets/images/' + $image.BaseName + '.t3x'),
                    [System.IO.Compression.CompressionLevel]::Optimal) | Out-Null
            }
            [void]$imageSizes.AppendLine('}')
            $sizeEntry = $game.CreateEntry('image_sizes.lua')
            $sizeWriter = New-Object System.IO.StreamWriter($sizeEntry.Open(), (New-Object System.Text.UTF8Encoding($false)))
            try { $sizeWriter.Write($imageSizes.ToString()) } finally { $sizeWriter.Dispose() }
            # Keep the original pixel faces; CTR expects BCFNT instead of desktop TTF.
            $fontTool = 'C:\devkitPro\tools\bin\mkbcfnt.exe'
            if (-not (Test-Path -LiteralPath $fontTool)) { throw 'mkbcfnt is required for original fonts.' }
            foreach ($font in (Get-ChildItem -LiteralPath (Join-Path $upstreamPath 'assets\fonts') -File -Filter '*.ttf')) {
                $converted = Join-Path $textureDir ($font.BaseName + '.bcfnt')
                & $fontTool -s 8 -o $converted $font.FullName
                if ($LASTEXITCODE -ne 0) { throw "Font conversion failed: $($font.Name)" }
                [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
                    $game, $converted, ('assets/fonts/' + $font.BaseName + '.bcfnt'),
                    [System.IO.Compression.CompressionLevel]::Optimal) | Out-Null
            }
            foreach ($sound in (Get-ChildItem -LiteralPath (Join-Path $upstreamPath 'assets\sounds') -File -Filter '*.ogg')) {
                [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
                    $game, $sound.FullName, ('assets/sounds/' + $sound.Name),
                    [System.IO.Compression.CompressionLevel]::Optimal) | Out-Null
            }
        }
        [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
            $game, (Join-Path $projectRoot 'docs\lovepotion-license.md'), 'lovepotion-license.md',
            [System.IO.Compression.CompressionLevel]::Optimal) | Out-Null
        if ($usesLuaJIT) {
            [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
                $game, (Join-Path $projectRoot '.tools\luajit-src\COPYRIGHT'), 'LuaJIT-COPYRIGHT',
                [System.IO.Compression.CompressionLevel]::Optimal) | Out-Null
        }
    } finally { $game.Dispose() }

    if ($Original) {
        & python (Join-Path $PSScriptRoot 'normalize-game-archive.py') $gamePath --runtime $provenanceRuntime --ui $UI --optimizations $Optimizations
        if ($LASTEXITCODE -ne 0) { throw 'Reproducible payload packaging failed.' }
    }

    # Official manual-fusing format: runtime binary followed by a .love ZIP.
    $output = [System.IO.File]::Create($outputPath)
    try {
        foreach ($part in @($runtimePath, $gamePath)) {
            $inputStream = [System.IO.File]::OpenRead($part)
            try { $inputStream.CopyTo($output) } finally { $inputStream.Dispose() }
        }
    } finally { $output.Dispose() }

    $names = @($archiveName, $binaryName)
    $sdArchiveName = $null
    if ($Original -and -not $Azahar) {
        $sdArchiveName = $targetName + '-sd.zip'
        $sdArchivePath = Join-Path $packageDir $sdArchiveName
        $sdArchive = [System.IO.Compression.ZipFile]::Open($sdArchivePath, [System.IO.Compression.ZipArchiveMode]::Create)
        try {
            $applicationPath = '3ds/' + $targetName + '/' + $binaryName
            [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
                $sdArchive, $outputPath, $applicationPath,
                [System.IO.Compression.CompressionLevel]::Optimal) | Out-Null
        } finally { $sdArchive.Dispose() }
        $names += $sdArchiveName
    }

    Publish-BuildOutputs $packageDir $outputDir $names
    $published = $true
    Write-Output "Built: $(Join-Path $outputDir $binaryName)"
    if ($sdArchiveName) { Write-Output "SD card archive: $(Join-Path $outputDir $sdArchiveName)" }
} finally {
    try {
        if ([System.IO.Directory]::Exists($packageDir)) {
            $files = @(Get-ChildItem -LiteralPath $packageDir -File -Force)
            $backups = $files | Where-Object Extension -eq '.previous'
            if ($published -or -not $backups) {
                foreach ($file in $files) { [System.IO.File]::Delete($file.FullName) }
                [System.IO.Directory]::Delete($packageDir)
            } else {
                Write-Warning "Recovery files remain in $packageDir."
            }
        }
    } catch {
        Write-Warning "Could not remove staging files from $packageDir. $($_.Exception.Message)"
    } finally { $packagingLock.Dispose() }
}
