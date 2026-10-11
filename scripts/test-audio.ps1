$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$reportPath = Join-Path $projectRoot 'build\audio-test-result.txt'
New-Item -ItemType Directory -Path (Join-Path $projectRoot 'build') -Force | Out-Null
if (Test-Path -LiteralPath $reportPath) { Remove-Item -LiteralPath $reportPath }
$testProcess = Start-Process -FilePath (Join-Path $projectRoot 'upstream\SNKRX\engine\love\lovec.exe') `
    -ArgumentList ('"' + (Join-Path $projectRoot 'tests\port-audio') + '"') `
    -WorkingDirectory $projectRoot -WindowStyle Hidden -PassThru
if (-not $testProcess.WaitForExit(30000)) { $testProcess.Kill(); throw 'Audio test timed out.' }
if (-not (Test-Path -LiteralPath $reportPath)) { throw 'Audio test produced no report.' }
$result = Get-Content -Raw -LiteralPath $reportPath
Write-Output $result
if ($testProcess.ExitCode -ne 0 -or -not $result.StartsWith('PASS:')) { throw 'Audio compatibility test failed.' }
