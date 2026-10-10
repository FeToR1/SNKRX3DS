param([Parameter(Mandatory)][string]$SourceText)
$ErrorActionPreference = 'Stop'
$guard = 'if tostring(cx) == tostring(0/0) or tostring(cy) == tostring(0/0) then goto continue end'
if (-not $SourceText.Contains($guard) -or -not $SourceText.Contains('::continue::')) {
    throw 'Upstream Group changed; review the Lua 5.1 compatibility patch.'
}
$cellPattern = '(?ms)^  self\.cells = \{\}\r?\n  for _, object in ipairs\(self\.objects\) do\r?\n    local cx, cy = .*?    ::continue::\r?\n  end'
if ([regex]::Matches($SourceText, $cellPattern).Count -ne 1) {
    throw 'Upstream cell indexing changed; review the deferred index.'
}
# Keep the exact end-of-update membership/coordinates, including objects that
# will be deleted below. Build buckets only if the next step actually queries.
$SourceText = [regex]::Replace($SourceText, $cellPattern, '  snapshotCells(self)')
$updatePattern = '(?ms)^  for _, object in ipairs\(self\.objects\) do\r?\n    if object\.force_update then\r?\n      object:update\(1/refresh_rate\)\r?\n    else\r?\n      object:update\(dt\)\r?\n    end\r?\n  end'
if ([regex]::Matches($SourceText, $updatePattern).Count -ne 1) { throw 'Upstream update order changed.' }
$update = @'
  local objects, index = self.objects, 1
  while objects[index] do
    local object = objects[index]
    if object.force_update then object:update(1/refresh_rate) else object:update(dt) end
    index = index + 1
  end
'@
$SourceText = [regex]::Replace($SourceText, $updatePattern, $update)
"local snapshotCells = require('optimizations').snapshotCells`n" + $SourceText
