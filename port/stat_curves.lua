-- The desktop game builds these 5000-entry arrays for every stats update.
-- Keep identical recurrences/rounding, expanding each shared curve on demand.
local C = {}
local initial = {0, 1, 3, 3, 4, 6, 5, 6, 9, 7, 8, 12, 10, 11, 15, 12, 13, 18, 16, 17, 21, 17, 20, 24, 25}
local bossFirst = {0, 0, 3, 0, 0, 6, 0, 0, 9, 0, 0, 12, 0, 0, 18, 0, 0, 40, 0, 0, 32, 0, 0, 64, 90}
local bossSecond = {0, 0, 24, 0, 0, 28, 0, 0, 32, 0, 0, 36, 0, 0, 44, 0, 0, 64, 0, 0, 48, 0, 0, 80, 100}
local curves = {}
function C.get(kind, level)
  local curve = curves[kind]
  if not curve then
    local values = {}
    for i = 1, 25 do values[i] = kind == 'boss' and bossFirst[i] or initial[i] end
    if kind == 'boss' then for i = 26, 50 do values[i] = bossSecond[i-25] end end
    curve = {values = values, count = kind == 'boss' and 50 or 25,
      k = kind == 'critter' and 1.2 or 1.07}
    curves[kind] = curve
  end
  local limit = math.min(5000, math.max(150, level))
  local values = curve.values
  for i = curve.count + 1, limit do
    local n = i % 25
    if n == 0 then
      n = 25
      curve.k = curve.k + (kind == 'critter' and 0.2 or 0.07)
    end
    if kind == 'boss' then values[i] = bossSecond[n]*curve.k
    elseif kind == 'seeker' then values[i] = values[i-10]*curve.k
    else values[i] = values[n]*curve.k end
  end
  curve.count = math.max(curve.count, limit)
  return values
end
return C
