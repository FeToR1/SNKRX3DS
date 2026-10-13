param([string]$BaselineArchive = '.tools\performance-perf2.love',
    [string]$NewArchive = 'dist\release\snkrx3ds-game.love',
    [string]$LegacyArchive = 'dist\variants\snkrx3ds-game-legacy\snkrx3ds-game-legacy.love',
    [string]$OutputDir = 'docs\performance\perf-04\benchmarks', [switch]$Long)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$output = Join-Path $projectRoot $OutputDir
New-Item -ItemType Directory -Path $output -Force | Out-Null
$configuration = Join-Path $env:APPDATA 'Azahar\config\qt-config.ini'
@{utc=(Get-Date).ToUniversalTime().ToString('o'); baseline_sha256=(Get-FileHash (Join-Path $projectRoot $BaselineArchive)).Hash;
  new_sha256=(Get-FileHash (Join-Path $projectRoot $NewArchive)).Hash; legacy_sha256=(Get-FileHash (Join-Path $projectRoot $LegacyArchive)).Hash;
  custom_runtime_sha256=(Get-FileHash (Join-Path $projectRoot '.tools\lovepotion-build\lovepotion.3dsx')).Hash;
  official_runtime_archive_sha256=(Get-FileHash (Join-Path $projectRoot '.tools\lovepotion-3.0.2\runtime.zip')).Hash;
  emulator_sha256=(Get-FileHash 'D:\Applications\Azahar\azahar.exe').Hash;
  emulator_version=@(Get-Content (Join-Path $env:APPDATA 'Azahar\log\azahar_log.txt') -TotalCount 12 | Select-String 'Azahar Version:' | ForEach-Object { $_.Line -replace '.*Azahar Version:\s*','' });
  config_sha256=(Get-FileHash $configuration).Hash; config_relevant=@(Get-Content $configuration | Select-String 'cpu_clock|resolution_factor|is_new_3ds|frame_limit' | ForEach-Object { $_.Line });
  fixed_seed=327; heroes=4; baseline_step='1/60; dt capped at 0.1; excess time discarded'; new_step='1/60; at most six steps per render, debt retained'; note='Controlled combat; minimum enemy count, natural spawning continues; fixture HP protects the test party.'} |
  ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $output 'manifest.json') -Encoding UTF8
$save = Join-Path $env:APPDATA 'Azahar\sdmc\save\snkrx3ds-benchmark'
$cases = @()
foreach ($enemies in @(2, 8, 16, 32)) {
    foreach ($variant in @('before','new')) {
        $cases += @{name="$variant-4h${enemies}e"; variant=$variant; enemies=$enemies; roster='classic'; level=1; frames=120}
    }
}
$cases += @{name='legacy-4h8e'; variant='legacy'; enemies=8; roster='classic'; level=1; frames=120}
foreach ($variant in @('before','new')) {
    $cases += @{name="$variant-projectiles-l3-16e"; variant=$variant; enemies=16; roster='projectiles'; level=3; frames=120}
}
if ($Long) { $cases += @{name='new-colors-long-16e'; variant='new'; enemies=16; roster='colors'; level=1; frames=1800} }
foreach ($case in $cases) {
    Write-Output ("Measuring " + $case.name)
    $args = @{Heroes=4; Enemies=$case.enemies; Frames=$case.frames; Roster=$case.roster; UnitLevel=$case.level;
      Metrics=$true; Wait=$true; TimeoutMinutes=30}
    if ($case.variant -eq 'before') { $args.GameArchive = Join-Path $projectRoot $BaselineArchive }
    else {
        $args.Native=$true; $args.RuntimePath=Join-Path $projectRoot '.tools\lovepotion-build\lovepotion.3dsx'
        $args.GameArchive=Join-Path $projectRoot $(if ($case.variant -eq 'legacy') { $LegacyArchive } else { $NewArchive })
    }
    & (Join-Path $PSScriptRoot 'benchmark-game.ps1') @args
    foreach ($file in @('benchmark.txt','frame-metrics.txt','frame-metrics.csv')) {
        Copy-Item -LiteralPath (Join-Path $save $file) -Destination (Join-Path $output ($case.name + '-' + $file))
    }
    if ((Get-Content -Raw -LiteralPath (Join-Path $save 'boot-status.txt')).Contains('failed')) { throw 'Game reported an error.' }
}
Write-Output "Suite complete: $output"
