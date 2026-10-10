param()
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$reportPath = Join-Path $projectRoot 'build\lua-test-result.txt'
New-Item -ItemType Directory -Path (Join-Path $projectRoot 'build') -Force | Out-Null
if (Test-Path -LiteralPath $reportPath) { Remove-Item -LiteralPath $reportPath }
$runtimePath = Join-Path $projectRoot 'upstream\SNKRX\engine\love\lovec.exe'
$testPath = Join-Path $projectRoot 'tests\physics'
$process = Start-Process -FilePath $runtimePath -ArgumentList ('"' + $testPath + '"') `
    -WorkingDirectory $projectRoot -WindowStyle Hidden -PassThru
if (-not $process.WaitForExit(30000)) {
    $process.Kill()
    throw 'Desktop LOVE physics test timed out.'
}
if (-not (Test-Path -LiteralPath $reportPath)) {
    throw 'Desktop LOVE did not produce a test report.'
}
$result = Get-Content -Raw -LiteralPath $reportPath
Write-Output $result
if ($process.ExitCode -ne 0 -or -not $result.StartsWith('PASS:')) { throw 'Lua physics test failed.' }
