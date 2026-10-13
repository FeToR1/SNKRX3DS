param([Parameter(Mandatory)][ValidatePattern('^[A-Za-z]:\\?$')][string]$Drive,
    [string]$BuildPath = 'dist\release\snkrx3ds-game.3dsx')
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$root = $Drive.TrimEnd('\') + '\'
$disk = Get-CimInstance Win32_LogicalDisk -Filter ("DeviceID='" + $root.Substring(0,2) + "'")
if (-not $disk -or $disk.DriveType -ne 2 -or $disk.FileSystem -ne 'FAT32') { throw 'Expected an explicitly selected removable FAT32 card.' }
if (-not (Test-Path -LiteralPath (Join-Path $root 'Nintendo 3DS'))) { throw 'Selected card has no Nintendo 3DS folder.' }
$source = (Resolve-Path -LiteralPath (Join-Path $projectRoot $BuildPath)).Path
$bytes = [System.IO.File]::ReadAllBytes($source)
if ([System.Text.Encoding]::ASCII.GetString($bytes, 0, 4) -ne '3DSX') { throw 'Not a 3DSX executable.' }
# Python understands the ZIP offsets after the executable prefix; .NET's
# ZipArchive interprets this fused format as a damaged ZIP.
$validation = @'
import sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as game:
    assert 'benchmark.lua' not in game.namelist(), 'Refusing an automated test build'
    assert 'snkrx.lua' in game.namelist() and 'port_config.lua' in game.namelist()
    assert b'SNKRX_BENCHMARK = true' not in game.read('main.lua')
    assert b'Random(327)' not in game.read('main.lua')
print('Production payload verified before SD write.')
'@
& python -c $validation $source
if ($LASTEXITCODE -ne 0) { throw 'Production payload validation failed; no SD files were changed.' }
$firmware = @{}
foreach ($name in @('boot.firm','boot.3dsx')) {
    $path = Join-Path $root $name
    if (Test-Path -LiteralPath $path) { $firmware[$name] = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash }
}
$directory = Join-Path $root '3ds\snkrx3ds-game'
$target = Join-Path $directory 'snkrx3ds-game.3dsx'
$backupDir = Join-Path $projectRoot ('.tools\sd-backups\' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
if (Test-Path -LiteralPath $target) {
    Copy-Item -LiteralPath $target -Destination (Join-Path $backupDir 'snkrx3ds-game.3dsx')
    if ((Get-FileHash -LiteralPath $target).Hash -ne (Get-FileHash -LiteralPath (Join-Path $backupDir 'snkrx3ds-game.3dsx')).Hash) { throw 'Backup checksum mismatch.' }
}
New-Item -ItemType Directory -Path $directory -Force | Out-Null
$temporary = Join-Path $directory 'snkrx3ds-game.tmp'
Copy-Item -LiteralPath $source -Destination $temporary
$hash = (Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash
if ((Get-FileHash -LiteralPath $temporary -Algorithm SHA256).Hash -ne $hash) { throw 'SD copy checksum mismatch; previous game is intact.' }
Move-Item -LiteralPath $temporary -Destination $target -Force
if ((Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash -ne $hash) { throw 'Installed checksum mismatch.' }
foreach ($name in $firmware.Keys) {
    if ((Get-FileHash -LiteralPath (Join-Path $root $name) -Algorithm SHA256).Hash -ne $firmware[$name]) { throw ('Firmware checksum changed: ' + $name) }
}
@{card=$root; label=$disk.VolumeName; installed=$target; bytes=$bytes.Length; sha256=$hash;
  backup=$backupDir; firmware_unchanged=$firmware} | ConvertTo-Json |
  Set-Content -LiteralPath (Join-Path $projectRoot '.tools\sd-installation.json') -Encoding UTF8
Write-Output "Installed: $target ($($bytes.Length) bytes); SHA256 $hash"
Write-Output "Previous game backup: $backupDir; firmware checksums unchanged."
