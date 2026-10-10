$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$reportPath = Join-Path $projectRoot 'build\port-test-result.txt'
New-Item -ItemType Directory -Path (Join-Path $projectRoot 'build') -Force | Out-Null
$patchedStats = & (Join-Path $PSScriptRoot 'patch-game-stats.ps1') -SourceText ([System.IO.File]::ReadAllText((Join-Path $projectRoot 'upstream\SNKRX\objects.lua')))
[System.IO.File]::WriteAllText((Join-Path $projectRoot 'build\patched-objects.lua'), $patchedStats, (New-Object System.Text.UTF8Encoding($false)))
$patchedPhysics = & (Join-Path $PSScriptRoot 'patch-game-physics.ps1') -SourceText ([System.IO.File]::ReadAllText((Join-Path $projectRoot 'upstream\SNKRX\engine\game\gameobject.lua')))
[System.IO.File]::WriteAllText((Join-Path $projectRoot 'build\patched-gameobject.lua'), $patchedPhysics, (New-Object System.Text.UTF8Encoding($false)))
$patchedGroup = & (Join-Path $PSScriptRoot 'patch-game-group.ps1') -SourceText ([System.IO.File]::ReadAllText((Join-Path $projectRoot 'upstream\SNKRX\engine\game\group.lua')))
[System.IO.File]::WriteAllText((Join-Path $projectRoot 'build\patched-group.lua'), $patchedGroup, (New-Object System.Text.UTF8Encoding($false)))
if (Test-Path -LiteralPath $reportPath) { Remove-Item -LiteralPath $reportPath }
$testProcess = Start-Process -FilePath (Join-Path $projectRoot 'upstream\SNKRX\engine\love\lovec.exe') `
    -ArgumentList ('"' + (Join-Path $projectRoot 'tests\port-optimizations') + '"') `
    -WorkingDirectory $projectRoot -WindowStyle Hidden -PassThru
if (-not $testProcess.WaitForExit(30000)) { $testProcess.Kill(); throw 'Port compatibility test timed out.' }
if (-not (Test-Path -LiteralPath $reportPath)) { throw 'Port test produced no report.' }
$result = Get-Content -Raw -LiteralPath $reportPath
Write-Output $result
if ($testProcess.ExitCode -ne 0 -or -not $result.StartsWith('PASS:')) { throw 'Port compatibility test failed.' }
