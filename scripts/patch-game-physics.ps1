param([Parameter(Mandatory)][string]$SourceText)
$ErrorActionPreference = 'Stop'
$vertices = 'self.shape.vertices = {self.body:getWorldPoints(self.fixture:getShape():getPoints())}'
$position = 'self.shape:move_to(self:get_position())'
if ([regex]::Matches($SourceText, [regex]::Escape($vertices)).Count -ne 1 -or
    [regex]::Matches($SourceText, [regex]::Escape($position)).Count -ne 1) {
    throw 'Upstream geometry synchronization changed; review the physics optimization.'
}
$replacement = @'
if self._pointsFixture ~= self.fixture then
        self._pointsFixture = self.fixture
        self._localBodyPoints = {self.fixture:getShape():getPoints()}
      end
      self.shape.vertices = {self.body:getWorldPoints(unpack(self._localBodyPoints))}
'@
# update_physics has just read the body position. Nothing in between moves it.
$SourceText = $SourceText.Replace($vertices, $replacement).Replace($position, 'self.shape:move_to(self.x, self.y)')
$shapePattern = '(?ms)^    if self\.shape\.vertices and self\.body then\r?\n(.*?)^      self\.shape:get_centroid\(\)\r?\n    end\r?\n    if self\.body then\r?\n      self\.shape:move_to\(self\.x, self\.y\)\r?\n    end'
if ([regex]::Matches($SourceText, $shapePattern).Count -ne 1) { throw 'Upstream shape updates changed.' }
$SourceText = [regex]::Replace($SourceText, $shapePattern, [System.Text.RegularExpressions.MatchEvaluator]{
    param($match)
    "    local synchronized = false`n    if self.shape.vertices and self.body then`n" +
    "      synchronized = syncRectangle(self)`n      if not synchronized then`n" +
    $match.Groups[1].Value + "      self.shape:get_centroid()`n      end`n    end`n" +
    "    if self.body and not synchronized then`n      self.shape:move_to(self.x, self.y)`n    end"
})
$animationPattern = '(?m)^  self\.t:update\(dt\)\r?\n  self\.springs:update\(dt\)\r?\n  self\.flashes:update\(dt\)\r?\n  self\.hfx:update\(dt\)\r?\n  self\.spring:update\(dt\)'
if ([regex]::Matches($SourceText, $animationPattern).Count -ne 1) {
    throw 'Upstream animation updates changed; review the idle animation optimization.'
}
$animations = @'
  -- Empty containers have no callbacks; preserve their clocks for later use.
  if next(self.t.triggers) then self.t:update(dt)
  else self.t.time = self.t.time + dt end
  if #self.springs.names > 0 then self.springs:update(dt) end
  local flashTrigger = self.flashes.trigger
  if next(flashTrigger.triggers) then self.flashes:update(dt)
  else flashTrigger.time = flashTrigger.time + dt end
  if #self.hfx.names > 0 or (self.hfx.parent and self.hfx.parent.dead) then self.hfx:update(dt) end
  local spring = self.spring
  if spring.v ~= 0 or spring.x ~= spring.target_x then spring:update(dt) end
'@
"local syncRectangle = require('optimizations').syncRectangle`n" + [regex]::Replace($SourceText, $animationPattern, $animations)
