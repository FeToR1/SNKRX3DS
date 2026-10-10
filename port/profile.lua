-- Optional method timings; enable with profile.enabled in this game's save dir.
-- Times are inclusive (nested rows must not be added together).
local P = {totals = {}, frames = 0}
local clock = love.timer.getTime
function P.add(name, elapsed)
  local row = P.totals[name]
  if not row then row = {time = 0, calls = 0, max = 0}; P.totals[name] = row end
  row.time, row.calls = row.time + elapsed, row.calls + 1
  row.max = math.max(row.max, elapsed)
end
function P.wrap(target, method, label)
  local original = target[method]
  target[method] = function(...)
    local started = clock()
    local a, b, c = original(...)
    P.add(label, clock() - started)
    return a, b, c
  end
end
function P.wrapMixin(target, method, label)
  local original = target[method]
  P.wrap(target, method, label)
  for _, class in pairs(_G) do
    if type(class) == 'table' and rawget(class, method) == original then class[method] = target[method] end
  end
end
function P.install()
  P.enabled = love.filesystem.getInfo('profile.enabled') ~= nil
  if not P.enabled then return end
  for _, spec in ipairs({{Input, 'update', 'Input.update'}, {Text, 'format_text', 'Text.format'},
    {Text, 'update', 'Text.update'}, {Text, 'draw', 'Text.draw'},
    {Font, 'get_text_width', 'Font.width'}, {Group, 'update', 'Group.update'},
    {Player, 'update', 'Player.update'}, {Player, 'draw', 'Player.draw'},
    {Trigger, 'update', 'Trigger.update'}, {Seeker, 'update', 'Seeker.update'},
    {Seeker, 'calculate_stats', 'Seeker.stats'}, {Seeker, 'steering_update', 'Seeker.steering'},
    {Seeker, 'steering_separate', 'Seeker.separate'}, {Seeker, 'seek_point', 'Seeker.seek'},
    {Seeker, 'wander', 'Seeker.wander'}}) do P.wrap(unpack(spec)) end
  for _, name in ipairs({'EnemyCritter', 'Projectile', 'EnemyProjectile', 'Area', 'DotArea',
      'HPBar', 'EffectBar', 'HitParticle', 'HitCircle', 'HitFX', 'Springs', 'Spring'}) do
    if _G[name] and _G[name].update then P.wrap(_G[name], 'update', name .. '.update') end
  end
  P.wrap(Player, 'calculate_stats', 'Player.stats')
  P.wrapMixin(GameObject, 'update_game_object', 'GameObject.update')
  P.wrapMixin(Physics, 'update_physics', 'Physics.update')
  P.wrap(Group, 'get_objects_in_shape', 'Group.shape_query')
  P.wrap(Group, 'get_objects_by_classes', 'Group.class_query')
  P.wrap(graphics, 'rectangle', 'Graphics.rectangle')
  P.wrap(graphics, 'circle', 'Graphics.circle')
  P.wrap(graphics, 'polygon', 'Graphics.polygon')
  local world = main.current.main and main.current.main.world
  if world then P.wrap(debug.getmetatable(world).__index, 'update', 'Box2D.step') end
end
function P.report()
  local names, lines = {}, {'phase=' .. (P.phase or 'whole-run'), 'frames=' .. P.frames, 'fps=' .. love.timer.getFPS(), 'inclusive timings (ms per displayed frame)'}
  for name in pairs(P.totals) do names[#names + 1] = name end
  table.sort(names)
  for _, name in ipairs(names) do
    local row = P.totals[name]
    lines[#lines + 1] = string.format('%s: %.3f ms/frame; %d calls; max %.3f ms', name,
      1000*row.time/math.max(P.frames, 1), row.calls, 1000*row.max)
  end
  love.filesystem.write('performance.txt', table.concat(lines, '\n') .. '\n')
end
return P
