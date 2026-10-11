param([Parameter(Mandatory)][string]$SourceText)
$ErrorActionPreference = 'Stop'
# Lua 5.1 has no goto. Preserve the original eager cell index with an if guard.
$guard = 'if tostring(cx) == tostring(0/0) or tostring(cy) == tostring(0/0) then goto continue end'
if ([regex]::Matches($SourceText, [regex]::Escape($guard)).Count -ne 1 -or
    [regex]::Matches($SourceText, '::continue::').Count -ne 1) {
    throw 'Upstream cell guard changed; review Lua 5.1 compatibility.'
}
$SourceText.Replace($guard, 'if not (tostring(cx) == tostring(0/0) or tostring(cy) == tostring(0/0)) then').Replace('::continue::', 'end')
