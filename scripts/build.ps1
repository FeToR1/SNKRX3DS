param([switch]$Azahar)

$ErrorActionPreference = 'Stop'
& (Join-Path $PSScriptRoot 'build-native.ps1')
& (Join-Path $PSScriptRoot 'build-lua.ps1') -Original -Native -Azahar:$Azahar
