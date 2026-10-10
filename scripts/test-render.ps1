$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$reportPath = Join-Path $projectRoot 'build\render-test-result.txt'
if (Test-Path -LiteralPath $reportPath) { Remove-Item -LiteralPath $reportPath }
$testProcess = Start-Process -FilePath (Join-Path $projectRoot 'upstream\SNKRX\engine\love\lovec.exe') `
    -ArgumentList ('"' + (Join-Path $projectRoot 'tests\text-batch') + '"') `
    -WorkingDirectory $projectRoot -WindowStyle Hidden -PassThru
if (-not $testProcess.WaitForExit(30000)) { $testProcess.Kill(); throw 'Render test timed out.' }
$result = Get-Content -Raw -LiteralPath $reportPath
Write-Output $result
if ($testProcess.ExitCode -ne 0 -or -not $result.StartsWith('PASS:')) { throw 'Render compatibility test failed.' }
