param([switch]$Profiler)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$sourceDir = Join-Path $projectRoot '.tools\luajit-src'
$commit = 'c6ffc141a8762b41703f9287d63d93622a13dd8f'
if (-not (Test-Path -LiteralPath (Join-Path $sourceDir '.git'))) {
    & git clone https://github.com/LuaJIT/LuaJIT.git $sourceDir
    if ($LASTEXITCODE -ne 0) { throw 'Cannot fetch LuaJIT source.' }
    & git -C $sourceDir checkout --detach $commit
    if ($LASTEXITCODE -ne 0) { throw 'Cannot select pinned LuaJIT revision.' }
}
if ((& git -C $sourceDir rev-parse HEAD).Trim() -ne $commit) { throw 'Unexpected LuaJIT revision; source was not overwritten.' }
$archive = Join-Path $projectRoot '.tools\mingw32-host.7z'
$hostDir = Join-Path $projectRoot '.tools\mingw32-host'
$hostCompiler = Join-Path $hostDir 'mingw32\bin\gcc.exe'
$url = 'https://github.com/niXman/mingw-builds-binaries/releases/download/16.2.0-rt_v14-rev1/i686-16.2.0-release-posix-dwarf-msvcrt-rt_v14-rev1.7z'
if (-not (Test-Path -LiteralPath $archive)) { Invoke-WebRequest -Uri $url -OutFile $archive }
if ((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash -ne '9773342CBA88EFE50E6F3DDD021AC6F1D9AC1957301705FE64DEF22F501F0DD4') {
    throw '32-bit host compiler archive checksum mismatch.'
}
if (-not (Test-Path -LiteralPath $hostCompiler)) {
    & 'C:\Program Files\7-Zip\7z.exe' x $archive ('-o' + $hostDir) -y -bso0 -bsp0
    if ($LASTEXITCODE -ne 0) { throw 'Cannot extract the local host compiler.' }
}
& python (Join-Path $PSScriptRoot 'patch-luajit-ctr.py')
if ($LASTEXITCODE -ne 0) { throw 'LuaJIT CTR patch failed.' }
& python (Join-Path $PSScriptRoot 'patch-luajit-profiler.py')
if ($LASTEXITCODE -ne 0) { throw 'LuaJIT profiler patch failed.' }
$libraryPath=Join-Path $sourceDir 'src\libluajit.a'
$releaseBackup=Join-Path $projectRoot '.tools\luajit-profiler-release-backup.a'
if ($Profiler) {
    $releaseHash=(Get-FileHash -LiteralPath $libraryPath -Algorithm SHA256).Hash
    Copy-Item -LiteralPath $libraryPath -Destination $releaseBackup
}
$profileFlags=if ($Profiler) { ' -DSNKRX_CTR_PROFILE=1' } else { '' }
$unixRoot = '/' + $projectRoot.Substring(0,1).ToLowerInvariant() + $projectRoot.Substring(2).Replace('\','/')
if ($unixRoot.Contains("'")) { throw 'Apostrophes in the project path are unsupported by this wrapper.' }
# -B rebuilds generated files with the current flags; do not retain the prototype's fixed hash seed.
$command = "cd '$unixRoot/.tools/luajit-src/src' && make -B -j4 libluajit.a " +
    "HOST_CC='$unixRoot/.tools/mingw32-host/mingw32/bin/gcc.exe' " +
    "CROSS=/opt/devkitpro/devkitARM/bin/arm-none-eabi- TARGET_SYS=Other " +
    "TARGET_CFLAGS='-O3 -march=armv6k -mtune=mpcore -mfloat-abi=hard -mtp=soft -I/opt/devkitpro/libctru/include -D__3DS__' " +
    "XCFLAGS='-DLUAJIT_USE_SYSMALLOC -DLUAJIT_DISABLE_JIT -DLUAJIT_DISABLE_FFI$profileFlags'"
try {
$ErrorActionPreference = 'Continue' # Windows PowerShell treats compiler warnings on stderr as errors.
& 'C:\devkitPro\msys2\usr\bin\bash.exe' -lc $command
$compileExit = $LASTEXITCODE
$ErrorActionPreference = 'Stop'
if ($compileExit -ne 0) { throw 'Interpreter-only LuaJIT build failed.' }
$metadataName=if ($Profiler) { 'luajit-profiler-build.json' } else { 'luajit-build.json' }
if ($Profiler) { Copy-Item -LiteralPath $libraryPath -Destination (Join-Path $projectRoot '.tools\libluajit-profiler.a') }
@{source_commit=$commit; jit=$false; ffi=$false; profiler=[bool]$Profiler; system_allocator=$true; hash_seed='CTR PS_GenerateRandomBytes';
  library_sha256=(Get-FileHash -LiteralPath $libraryPath).Hash;
  host_archive_sha256=(Get-FileHash -LiteralPath $archive).Hash; compiler='devkitARM 16.1.0; ARMv6k hard float -O3'} |
    ConvertTo-Json | Set-Content -LiteralPath (Join-Path $projectRoot ".tools\$metadataName") -Encoding UTF8
} finally {
    if ($Profiler) {
        Copy-Item -LiteralPath $releaseBackup -Destination $libraryPath
        if ((Get-FileHash -LiteralPath $libraryPath).Hash -ne $releaseHash) { throw 'Release LuaJIT library restore failed.' }
    }
}
