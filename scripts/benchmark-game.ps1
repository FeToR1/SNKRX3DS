param([switch]$Baseline, [switch]$Profile,
    [ValidateRange(1, 128)][int]$Enemies = 8,
    [ValidateRange(1, 4)][int]$Heroes = 1,
    [ValidateRange(30, 600)][int]$Frames = 120, [string]$GameArchive, [switch]$Wait)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$runtimeDir = Join-Path $projectRoot '.tools\lovepotion-3.0.2'
& (Join-Path $PSScriptRoot 'patch-lovepotion-azahar.ps1') `
    -InputPath (Join-Path $runtimeDir 'lovepotion.3dsx') `
    -OutputPath (Join-Path $runtimeDir 'benchmark-runtime.3dsx') `
    -ApplicationPath 'sdmc:/snkrx3ds-benchmark.3dsx'
$arguments = @((Join-Path $PSScriptRoot 'make-benchmark.py'))
$arguments += @('--enemies', "$Enemies", '--frames', "$Frames", '--heroes', "$Heroes")
if ($GameArchive) { $arguments += @('--game', $GameArchive) }
if ($Baseline) { $arguments += '--baseline' }
& python @arguments
if ($LASTEXITCODE -ne 0) { throw 'Benchmark packaging failed.' }
$sdRoot = Join-Path $env:APPDATA 'Azahar\sdmc'
$saveDir = Join-Path $sdRoot 'save\snkrx3ds-benchmark'
New-Item -ItemType Directory -Path $saveDir -Force | Out-Null
if ($Profile) { Set-Content -LiteralPath (Join-Path $saveDir 'profile.enabled') -Value '1' }
elseif (Test-Path -LiteralPath (Join-Path $saveDir 'profile.enabled')) {
    Remove-Item -LiteralPath (Join-Path $saveDir 'profile.enabled')
}
Copy-Item -LiteralPath (Join-Path $projectRoot '.tools\snkrx3ds-benchmark.3dsx') `
    -Destination (Join-Path $sdRoot 'snkrx3ds-benchmark.3dsx')
$reportPath = Join-Path $saveDir 'benchmark.txt'
Set-Content -LiteralPath $reportPath -Value 'starting'
$testProcess = Start-Process -FilePath 'D:\Applications\Azahar\azahar.exe' `
    -ArgumentList ('"' + (Join-Path $sdRoot 'snkrx3ds-benchmark.3dsx') + '"') -WindowStyle Hidden -PassThru
$testProcess.Id | Set-Content (Join-Path $projectRoot '.tools\benchmark-test.pid')
Write-Output "Test PID: $($testProcess.Id); report: $saveDir\benchmark.txt"
if ($Wait) {
    try {
        $deadline = (Get-Date).AddMinutes(3)
        do {
            Start-Sleep -Seconds 2
            $report = Get-Content -Raw -LiteralPath $reportPath
            if ($report.StartsWith('complete')) { Write-Output $report; return }
            if ($report.StartsWith('failed')) { throw $report }
            if ($testProcess.HasExited) { throw 'Azahar exited before the benchmark completed.' }
        } while ((Get-Date) -lt $deadline)
        throw 'Benchmark timed out.'
    } finally {
        if (-not $testProcess.HasExited) { $testProcess.Kill(); $testProcess.WaitForExit(5000) | Out-Null }
    }
}
