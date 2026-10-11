param([switch]$SkipConfigure, [ValidateSet('Lua51','LuaJIT')][string]$Lua = 'LuaJIT', [switch]$Prototypes,
    [ValidateSet('On','Off')][string]$Optimizations = 'On')
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$sourceDir = Join-Path $projectRoot '.tools\lovepotion-src'
$commit = '7f2b36a4fb472287dbb9c55151dbd8b26410b376'
if (-not (Test-Path -LiteralPath (Join-Path $sourceDir '.git'))) {
    & git clone --branch 3.0.2 --depth 1 https://github.com/lovebrew/lovepotion.git $sourceDir
    if ($LASTEXITCODE -ne 0) { throw 'Cannot fetch pinned runtime source.' }
}
if ((& git -C $sourceDir rev-parse HEAD).Trim() -ne $commit) { throw 'Unexpected runtime revision; source was not overwritten.' }
& python (Join-Path $PSScriptRoot 'prepare-native.py')
if ($LASTEXITCODE -ne 0) { throw 'Native extension patch failed.' }
& python (Join-Path $PSScriptRoot 'patch-rounded-cache.py')
if ($LASTEXITCODE -ne 0) { throw 'Renderer patch failed.' }
& python (Join-Path $PSScriptRoot 'patch-transform-point.py')
if ($LASTEXITCODE -ne 0) { throw 'Point-transform patch failed.' }
& python (Join-Path $PSScriptRoot 'patch-transform-stack.py')
if ($LASTEXITCODE -ne 0) { throw 'Transform-stack patch failed.' }
& python (Join-Path $PSScriptRoot 'patch-perf5-probes.py')
if ($LASTEXITCODE -ne 0) { throw 'Diagnostic probe patch failed.' }
foreach ($patch in @('patch-box2d-probe.py','patch-body-health.py','patch-triangle-batch.py','patch-command-ownership.py','patch-luajit-cmake.py','patch-frame-start.py','patch-frame-pacing.py','patch-perf6-fans.py','patch-rng-state.py')) {
    & python (Join-Path $PSScriptRoot $patch)
    if ($LASTEXITCODE -ne 0) { throw "Runtime patch failed: $patch" }
}
& python (Join-Path $PSScriptRoot 'patch-optimization-switch.py')
if ($LASTEXITCODE -ne 0) { throw 'Optimization switch patch failed.' }
& python (Join-Path $PSScriptRoot 'patch-audio-pitch.py')
if ($LASTEXITCODE -ne 0) { throw 'Audio pitch patch failed.' }
$unixRoot = '/' + $projectRoot.Substring(0,1).ToLowerInvariant() + $projectRoot.Substring(2).Replace('\','/')
if ($unixRoot.Contains("'")) { throw 'Apostrophes in the project path are unsupported by this build wrapper.' }
$bash = 'C:\devkitPro\msys2\usr\bin\bash.exe'
$buildName = if ($Lua -eq 'LuaJIT') { 'lovepotion-luajit-build' } else { 'lovepotion-build' }
if ($Optimizations -eq 'Off') { $buildName += '-unoptimized' }
$luaOptions = '-DSNKRX_LUAJIT_LIBRARY= -DSNKRX_LUAJIT_INCLUDE='
if ($Lua -eq 'LuaJIT') {
    if (-not (Test-Path -LiteralPath (Join-Path $projectRoot '.tools\luajit-build.json'))) {
        & (Join-Path $PSScriptRoot 'build-luajit.ps1')
    }
    $luaOptions = "-DSNKRX_LUAJIT_LIBRARY='$unixRoot/.tools/luajit-src/src/libluajit.a' -DSNKRX_LUAJIT_INCLUDE='$unixRoot/.tools/luajit-src/src'"
}
$prototypeValue = if ($Prototypes) { 'ON' } else { 'OFF' }
$optimizationValue = $Optimizations.ToUpperInvariant()
$cachePath = Join-Path $projectRoot ".tools\$buildName\CMakeCache.txt"
$configuredPrototype = (Test-Path -LiteralPath $cachePath) -and
    (Select-String -LiteralPath $cachePath -SimpleMatch "SNKRX_PERF5_PROTOTYPES:BOOL=$prototypeValue" -Quiet)
$configuredOptimizations = (Test-Path -LiteralPath $cachePath) -and
    (Select-String -LiteralPath $cachePath -SimpleMatch "SNKRX_OPTIMIZATIONS:BOOL=$optimizationValue" -Quiet)
if (-not $SkipConfigure -or -not $configuredPrototype -or -not $configuredOptimizations) {
    $ErrorActionPreference = 'Continue'
    & $bash -lc ("/opt/devkitpro/portlibs/3ds/bin/arm-none-eabi-cmake -S '$unixRoot/.tools/lovepotion-src' -B '$unixRoot/.tools/$buildName' -DCMAKE_BUILD_TYPE=Release $luaOptions -DSNKRX_PERF5_PROTOTYPES=$prototypeValue -DSNKRX_OPTIMIZATIONS=$optimizationValue")
    $configureExit = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    if ($configureExit -ne 0) { throw 'Runtime configuration failed. See docs/final-report.md for required portlibs.' }
}
$ErrorActionPreference = 'Continue' # Compiler warnings are not failures; enforce the exit code.
& $bash -lc ("cmake --build '$unixRoot/.tools/$buildName' -j 4")
$compileExit = $LASTEXITCODE
$ErrorActionPreference = 'Stop'
if ($compileExit -ne 0) { throw 'Native runtime build failed.' }
$binary = Join-Path $projectRoot ".tools\$buildName\lovepotion.3dsx"
$sourceHashes = @{}
foreach ($file in (Get-ChildItem -LiteralPath (Join-Path $projectRoot 'native') -File)) {
    $sourceHashes[$file.Name] = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
}
@{runtime_commit=$commit; https_commit='e1b77046dd3cf1a9f61ddeb63cb39d47c844c089';
  lua=$Lua; prototypes=[bool]$Prototypes; optimizations=$Optimizations; native_sources=$sourceHashes;
  binary_sha256=(Get-FileHash -LiteralPath $binary -Algorithm SHA256).Hash;
  native_sha256=(Get-FileHash -LiteralPath (Join-Path $projectRoot 'native\snkrx_native.cpp') -Algorithm SHA256).Hash;
  compiler='devkitARM; Release; native -O3 -ffp-contract=off'} |
    ConvertTo-Json | Set-Content -LiteralPath (Join-Path $projectRoot ".tools\native-$Lua-$Optimizations-build.json") -Encoding UTF8
if ($Optimizations -eq 'On') {
    Copy-Item -LiteralPath (Join-Path $projectRoot ".tools\native-$Lua-$Optimizations-build.json") -Destination (Join-Path $projectRoot ".tools\native-$Lua-build.json") -Force
}
Write-Output "Built native runtime: $binary"
