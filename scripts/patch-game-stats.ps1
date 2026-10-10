param([Parameter(Mandatory)][string]$SourceText)
$ErrorActionPreference = 'Stop'
# Replace only the five repeated curve-construction blocks in the pinned Unit.
# Preserve all base formulas, class multipliers, buffs and first-run behavior.
$pattern = '(?ms)(?<indent> +)local y = \{[^\r\n]+\}\r?\n(?<body>.*?)(?=\k<indent>self\.base_hp = )'
$matches = [regex]::Matches($SourceText, $pattern)
if ($matches.Count -ne 5) { throw 'Upstream stat curves changed; expected five constructions.' }
foreach ($match in $matches) {
    if (-not $match.Value.Contains('5000') -or -not $match.Value.Contains('local k = ')) {
        throw 'Upstream stat curve construction changed; review the optimization.'
    }
}
$SourceText = [regex]::Replace($SourceText, $pattern, [System.Text.RegularExpressions.MatchEvaluator]{
    param($match)
    $kind = if ($match.Value.Contains('local y2 = ')) { 'boss' }
        elseif ($match.Value.Contains('y[i-10]*k')) { 'seeker' }
        elseif ($match.Value.Contains('y[n]*k')) { 'critter' }
        else { throw 'Unknown upstream stat curve.' }
    $match.Groups['indent'].Value + "local y = require('stat_curves').get('$kind', x)`n"
})
# Calculate the seven independent multipliers in one ordered class traversal.
$fields = @('hp', 'dmg', 'aspd', 'area_dmg', 'area_size', 'def', 'mvspd')
$calculations = @()
foreach ($field in $fields) {
    $loop = "  for _, class in ipairs(self.classes) do self.class_${field}_m = self.class_${field}_m*class_stat_multipliers[class].$field end"
    if ([regex]::Matches($SourceText, [regex]::Escape($loop)).Count -ne 1) {
        throw "Upstream class multiplier changed: $field"
    }
    $SourceText = $SourceText.Replace($loop, '')
    $calculations += "    self.class_${field}_m = self.class_${field}_m*multiplier.$field"
}
$combined = "  for _, class in ipairs(self.classes) do`n    local multiplier = class_stat_multipliers[class]`n" +
    ($calculations -join "`n") + "`n  end`n"
$anchor = '  self.max_hp = (self.base_hp + self.class_hp_a + self.buff_hp_a)*self.class_hp_m*self.buff_hp_m'
if ([regex]::Matches($SourceText, [regex]::Escape($anchor)).Count -ne 1) { throw 'Upstream HP calculation changed.' }
$SourceText = $SourceText.Replace($anchor, $combined + $anchor)
# Base curves depend on level, NG+, boss identity and concrete unit class.
# Dynamic buffs and the original first-run HP reset still run every call.
$basePattern = '(?ms)(?<=function Unit:calculate_stats\(first_run\)\r?\n)(  if self:is\(Player\).*?)(?=  self\.base_aspd_m = 1)'
if ([regex]::Matches($SourceText, $basePattern).Count -ne 1) { throw 'Upstream base stats changed.' }
$SourceText = [regex]::Replace($SourceText, $basePattern, [System.Text.RegularExpressions.MatchEvaluator]{
    param($match)
    $start = @'
  local baseCache = self._baseStats
  local concreteClass = getmetatable(self)
  if baseCache and baseCache.level == self.level and baseCache.ng == current_new_game_plus and
      baseCache.boss == self.boss and baseCache.class == concreteClass and baseCache.is == self.is then
    self.base_hp, self.base_dmg, self.base_mvspd = baseCache.hp, baseCache.dmg, baseCache.mvspd
  else
'@
    $end = @'
    if self:is(Player) or self:is(Seeker) or self:is(Saboteur) or self:is(Automaton) or
        self:is(EnemyCritter) or self:is(Critter) or self:is(Overlord) then
      self._baseStats = {level = self.level, ng = current_new_game_plus, boss = self.boss,
        class = concreteClass, is = self.is, hp = self.base_hp, dmg = self.base_dmg, mvspd = self.base_mvspd}
    end
  end
'@
    $start + "`n" + $match.Groups[1].Value + $end + "`n"
})
$SourceText
