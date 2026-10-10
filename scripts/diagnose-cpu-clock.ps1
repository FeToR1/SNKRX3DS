# Diagnostic only. A CPU-clock comparison is not a hardware performance claim.
param([ValidateRange(100, 400)][int]$Percent = 300)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$configPath = Join-Path $env:APPDATA 'Azahar\config\qt-config.ini'
$reportPath = Join-Path $env:APPDATA 'Azahar\sdmc\save\snkrx3ds-benchmark\benchmark.txt'
$original = [System.IO.File]::ReadAllText($configPath)
$valuePattern = '(?m)^cpu_clock_percentage=[^\r\n]*'
$defaultPattern = '(?m)^cpu_clock_percentage\\default=[^\r\n]*'
$originalValue = [regex]::Match($original, $valuePattern).Value
$originalDefault = [regex]::Match($original, $defaultPattern).Value
if (-not $originalValue -or -not $originalDefault) { throw 'Missing CPU clock settings; diagnostic cancelled.' }
$testProcess = $null
try {
    $config = [regex]::Replace($original, $valuePattern, "cpu_clock_percentage=$Percent")
    $config = [regex]::Replace($config, $defaultPattern, 'cpu_clock_percentage\default=false')
    [System.IO.File]::WriteAllText($configPath, $config, (New-Object System.Text.UTF8Encoding($false)))
    & (Join-Path $PSScriptRoot 'benchmark-game.ps1')
    $testId = [int](Get-Content (Join-Path $projectRoot '.tools\benchmark-test.pid'))
    $testProcess = Get-Process -Id $testId
    $started = Get-Date
    do {
        Start-Sleep -Seconds 3
        $report = if (Test-Path -LiteralPath $reportPath) { Get-Content -Raw -LiteralPath $reportPath } else { '' }
        $updated = if (Test-Path -LiteralPath $reportPath) { (Get-Item -LiteralPath $reportPath).LastWriteTime -gt $started } else { $false }
        if ($updated -and ($report.StartsWith('complete') -or $report.StartsWith('failed'))) { break }
    } while ((Get-Date) -lt $started.AddMinutes(3))
    [System.IO.File]::WriteAllText((Join-Path $projectRoot ('build\benchmark-clock-' + $Percent + '.txt')),
        "CPU clock diagnostic: $Percent percent (not a console measurement)`n" + $report,
        (New-Object System.Text.UTF8Encoding($false)))
} finally {
    if ($testProcess -and -not $testProcess.HasExited) { $testProcess.Kill(); $testProcess.WaitForExit(5000) | Out-Null }
    # Restore only these two settings, retaining other settings changed meanwhile.
    $current = [System.IO.File]::ReadAllText($configPath)
    if ([regex]::Match($current, $valuePattern).Value -eq "cpu_clock_percentage=$Percent") {
        $current = [regex]::Replace($current, $valuePattern, $originalValue)
        $current = [regex]::Replace($current, $defaultPattern, $originalDefault)
        [System.IO.File]::WriteAllText($configPath, $current, (New-Object System.Text.UTF8Encoding($false)))
    }
    'Clock diagnostic finished; original CPU setting restored.' | Set-Content (Join-Path $projectRoot 'build\clock-diagnostic-status.txt')
}
