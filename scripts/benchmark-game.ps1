param([switch]$Baseline, [switch]$Profile,
    [ValidateRange(1, 128)][int]$Enemies = 8,
    [ValidateRange(1, 4)][int]$Heroes = 1,
    [ValidateRange(30, 6000)][int]$Frames = 120, [string]$GameArchive, [switch]$Wait,
    [switch]$Metrics, [ValidateRange(1, 120)][int]$TimeoutMinutes = 3,
    [ValidateSet('stress', 'integration', 'native', 'render','perf6','perf6-mass','audio')][string]$Scenario = 'stress', [string]$RuntimePath, [switch]$Native,
    [ValidateSet('classic', 'colors', 'projectiles')][string]$Roster = 'classic', [ValidateSet(1, 3)][int]$UnitLevel = 1,
    [ValidateSet(1,2,3)][int]$ArenaLevel = 1, [ValidateRange(0,60000)][int]$Steps = 0)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$pidFile = Join-Path $projectRoot '.tools\benchmark-test.pid'
if (Test-Path -LiteralPath $pidFile) {
    $priorId = Get-Content -LiteralPath $pidFile
    $prior = Get-Process -Id ([int]$priorId) -ErrorAction SilentlyContinue
    if ($prior -and $prior.ProcessName -eq 'azahar') { throw 'An isolated benchmark is still running; do not overwrite its SD archive.' }
}
$runtimeDir = Join-Path $projectRoot '.tools\lovepotion-3.0.2'
if (-not $RuntimePath) { $RuntimePath = Join-Path $runtimeDir 'lovepotion.3dsx' }
& (Join-Path $PSScriptRoot 'patch-lovepotion-azahar.ps1') `
    -InputPath $RuntimePath `
    -OutputPath (Join-Path $runtimeDir 'benchmark-runtime.3dsx') `
    -ApplicationPath 'sdmc:/snkrx3ds-benchmark.3dsx'
$arguments = @((Join-Path $PSScriptRoot 'make-benchmark.py'))
$arguments += @('--enemies', "$Enemies", '--frames', "$Frames", '--heroes', "$Heroes")
$arguments += @('--scenario', $Scenario)
$arguments += @('--roster', $Roster, '--unit-level', "$UnitLevel")
$arguments += @('--arena-level', "$ArenaLevel")
$arguments += @('--steps', "$Steps")
if ($GameArchive) { $arguments += @('--game', $GameArchive) }
if ($Native) { $arguments += '--native' }
if ($Baseline) { $arguments += '--baseline' }
& python @arguments
if ($LASTEXITCODE -ne 0) { throw 'Benchmark packaging failed.' }
$sdRoot = Join-Path $env:APPDATA 'Azahar\sdmc'
$saveDir = Join-Path $sdRoot 'save\snkrx3ds-benchmark'
New-Item -ItemType Directory -Path $saveDir -Force | Out-Null
if ($Metrics) { Set-Content -LiteralPath (Join-Path $saveDir 'metrics.enabled') -Value '1' }
elseif (Test-Path -LiteralPath (Join-Path $saveDir 'metrics.enabled')) {
    Remove-Item -LiteralPath (Join-Path $saveDir 'metrics.enabled')
}
if ($Profile) { Set-Content -LiteralPath (Join-Path $saveDir 'profile.enabled') -Value '1' }
elseif (Test-Path -LiteralPath (Join-Path $saveDir 'profile.enabled')) {
    Remove-Item -LiteralPath (Join-Path $saveDir 'profile.enabled')
}
Copy-Item -LiteralPath (Join-Path $projectRoot '.tools\snkrx3ds-benchmark.3dsx') `
    -Destination (Join-Path $sdRoot 'snkrx3ds-benchmark.3dsx')
$reportPath = Join-Path $saveDir 'benchmark.txt'
Set-Content -LiteralPath $reportPath -Value 'starting'
Set-Content -LiteralPath (Join-Path $saveDir 'boot-status.txt') -Value 'starting'
$testProcess = Start-Process -FilePath 'D:\Applications\Azahar\azahar.exe' `
    -ArgumentList ('"' + (Join-Path $sdRoot 'snkrx3ds-benchmark.3dsx') + '"') -WindowStyle Hidden -PassThru
$testProcess.Id | Set-Content (Join-Path $projectRoot '.tools\benchmark-test.pid')
Write-Output "Test PID: $($testProcess.Id); report: $saveDir\benchmark.txt"
if ($Wait) {
    try {
        $deadline = (Get-Date).AddMinutes($TimeoutMinutes)
        do {
            Start-Sleep -Seconds 2
            [string]$report = Get-Content -Raw -LiteralPath $reportPath
            if ($report -and $report.StartsWith('failed')) { throw $report }
            [string]$boot = Get-Content -Raw -LiteralPath (Join-Path $saveDir 'boot-status.txt')
            if ($boot -and $boot.StartsWith('failed')) { throw $boot }
            # Completion is announced before love.quit exports metrics again.
            # Wait for its final marker so we cannot kill the writer midway.
            if ($report -and $boot -and $report.StartsWith('complete') -and $boot.StartsWith('quit')) {
                if ($Metrics -and (Get-Item -LiteralPath (Join-Path $saveDir 'frame-metrics.csv')).Length -le 198) { throw 'Completed test has no metric samples.' }
                Write-Output $report; return
            }
            if ($testProcess.HasExited) { throw 'Azahar exited before the benchmark completed.' }
        } while ((Get-Date) -lt $deadline)
        throw 'Benchmark timed out.'
    } finally {
        if (-not $testProcess.HasExited) { $testProcess.Kill(); $testProcess.WaitForExit(5000) | Out-Null }
    }
}
