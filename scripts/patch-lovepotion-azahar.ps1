param(
    [Parameter(Mandatory = $true)][string]$InputPath,
    [Parameter(Mandatory = $true)][string]$OutputPath,
    [ValidatePattern('^sdmc:/[a-zA-Z0-9_-]+\.3dsx$')][string]$ApplicationPath = 'sdmc:/lovepotion.3dsx'
)
$ErrorActionPreference = 'Stop'

# Patch only the embedded boot.lua in the pinned 3.0.2 runtime. Preserve its
# byte count so all executable offsets, relocations and embedded RomFS stay valid.
$original = @'
function love.boot()
    -- This is absolutely needed.
    require("love.filesystem")

    love.rawGameArguments = arg

    local arg0 = love.arg.getLow(love.rawGameArguments)
    love.filesystem.init(arg0)
'@
$replacement = @'
function love.boot()
    -- Modified by SNKRX3DS for Azahar.
    require("love.filesystem")
    love.rawGameArguments=arg
    local arg0="sdmc:/lovepotion.3dsx"
    love.filesystem.init(arg0)
'@
$original = $original.Replace("`r`n", "`n")
$replacement = $replacement.Replace("`r`n", "`n")
$replacement = $replacement.Replace('sdmc:/lovepotion.3dsx', $ApplicationPath)
if ($replacement.Length -gt $original.Length) { throw 'Startup patch exceeds reserved space.' }
$bytes = [System.IO.File]::ReadAllBytes($InputPath)
$ascii = [System.Text.Encoding]::ASCII
$text = $ascii.GetString($bytes)
$offset = $text.IndexOf($original, [StringComparison]::Ordinal)
if ($offset -lt 0 -or $text.IndexOf($original, $offset + 1, [StringComparison]::Ordinal) -ge 0) {
    throw 'Expected a single matching LOVE Potion 3.0.2 boot script; refusing to patch.'
}
$patch = $ascii.GetBytes($replacement.PadRight($original.Length))
[System.Buffer]::BlockCopy($patch, 0, $bytes, $offset, $patch.Length)
[System.IO.File]::WriteAllBytes($OutputPath, $bytes)
