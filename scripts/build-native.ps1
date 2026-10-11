param([switch]$SkipConfigure)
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
$unixRoot = '/' + $projectRoot.Substring(0,1).ToLowerInvariant() + $projectRoot.Substring(2).Replace('\','/')
if ($unixRoot.Contains("'")) { throw 'Apostrophes in the project path are unsupported by this build wrapper.' }
$bash = 'C:\devkitPro\msys2\usr\bin\bash.exe'
if (-not $SkipConfigure) {
    & $bash -lc ("/opt/devkitpro/portlibs/3ds/bin/arm-none-eabi-cmake -S '$unixRoot/.tools/lovepotion-src' -B '$unixRoot/.tools/lovepotion-build' -DCMAKE_BUILD_TYPE=Release")
    if ($LASTEXITCODE -ne 0) { throw 'Runtime configuration failed. See docs/final-report.md for required portlibs.' }
}
& $bash -lc ("cmake --build '$unixRoot/.tools/lovepotion-build' -j 4")
if ($LASTEXITCODE -ne 0) { throw 'Native runtime build failed.' }
$binary = Join-Path $projectRoot '.tools\lovepotion-build\lovepotion.3dsx'
@{runtime_commit=$commit; https_commit='e1b77046dd3cf1a9f61ddeb63cb39d47c844c089';
  binary_sha256=(Get-FileHash -LiteralPath $binary -Algorithm SHA256).Hash;
  native_sha256=(Get-FileHash -LiteralPath (Join-Path $projectRoot 'native\snkrx_native.cpp') -Algorithm SHA256).Hash;
  compiler='devkitARM; Release; native -O3 -ffp-contract=off'} |
    ConvertTo-Json | Set-Content -LiteralPath (Join-Path $projectRoot '.tools\native-build.json') -Encoding UTF8
Write-Output "Built native runtime: $binary"
