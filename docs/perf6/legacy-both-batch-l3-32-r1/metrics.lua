-- Opt-in, one set of timers per displayed frame. No I/O in the measured loop.
-- Present includes GPU synchronization/VBlank; it is not a pure GPU timer.
local M = {enabled = false, phases = {}, current = {}, last = {}}
local clock
function M.install()
  if M.installed then return end
  M.installed = true
  M.enabled = love.filesystem.getInfo('metrics.enabled') ~= nil
  if not M.enabled then return end
  clock = love.timer.getTime
  local load, update, draw, present, active = love.load, love.update, love.draw, love.graphics.present, love.graphics.setActiveScreen
  local stats = {}
  function love.load(...)
    load(...)
    -- The physics binding exposes its shared method table after world creation.
    local state = main and main.current
    local world = state and state.main and state.main.world
    if world then
      local methods = debug.getmetatable(world).__index
      local step = methods.update
      methods.update = function(self, ...)
        local t = clock()
        step(self, ...)
        M.current.physics = (M.current.physics or 0) + clock() - t
      end
    end
  end
  function love.update(dt)
    M.current = {dt = dt, draw = 0, physics = 0, begin = 0}
    local t, before = clock(), frame or 0
    update(dt)
    M.current.update, M.current.steps = clock() - t, (frame or 0) - before
    M.current.debt = SNKRX_SIMULATION_DEBT or 0
  end
  if active then
    love.graphics.setActiveScreen = function(...)
      local t = clock(); active(...)
      M.current.begin = (M.current.begin or 0) + clock() - t
    end
  end
  function love.draw(screen)
    local t = clock()
    draw(screen)
    M.current.draw = M.current.draw + clock() - t
  end
  love.graphics.present = function(...)
    local t = clock()
    present(...)
    local ended = clock()
    M.current.present = ended - t
    M.current.frame = M.previousEnd and ended - M.previousEnd or M.current.dt
    M.previousEnd = ended
    if love.graphics.getStats then
      stats = love.graphics.getStats(stats)
      M.current.gpu, M.current.cpu = stats.gputime or 0, stats.cputime or 0
      M.current.drawcalls, M.current.textureMemory = stats.drawcalls or 0, stats.texturememory or 0
    end
    M.last = M.current
  end
end

function M.sample(phase, enemies, objects, projectiles, effects)
  if not M.enabled then return end
  M.current.counts = {phase, enemies, objects, projectiles, effects, collectgarbage('count')/1024}
  if not M.last.present or not M.last.counts then return end
  local counts = M.last.counts
  local rows = M.phases[counts[1]]
  if not rows then rows = {}; M.phases[counts[1]] = rows end
  if #rows >= 6000 then return end
  local r = M.last
  rows[#rows + 1] = {1000*r.frame, 1000*r.update, 1000*r.draw, 1000*r.present,
    1000*r.physics, r.steps, counts[2], counts[3], counts[4], counts[5], counts[6],
    1000*(r.begin or 0), r.gpu or 0, r.cpu or 0, r.drawcalls or 0, r.textureMemory or 0,
    r.debt*1000, r.dt*1000}
end

local function distribution(rows, column)
  local a, sum, long = {}, 0, 0
  for i = 1, #rows do
    local n = rows[i][column]; a[i], sum = n, sum + n
    if n > 16.667 then long = long + 1 end
  end
  table.sort(a)
  local function q(p) return a[math.max(1, math.ceil(#a*p))] or 0 end
  return string.format('mean=%.3f median=%.3f p95=%.3f p99=%.3f max=%.3f long=%d',
    sum/math.max(#a, 1), q(.5), q(.95), q(.99), q(1), long)
end
function M.report()
  if not M.enabled then return end
  local csv = {'phase,frame_ms,update_ms,draw_ms,present_ms,physics_ms,steps,enemies,objects,projectiles,effects,lua_mb,begin_ms,gpu_reported_ms,cpu_reported_ms,drawcalls,texture_bytes,simulation_debt_ms,sim_dt_ms'}
  local lines = {'Frame time is the interval between complete present calls, including event processing/waits.',
    'Present includes synchronization; emulator delays cannot be isolated from these timers.',
    'Update/draw are inclusive; physics is included in update. No allocation counter is available.'}
  for phase, rows in pairs(M.phases) do
    lines[#lines + 1] = phase .. ' samples=' .. #rows
    for i, name in ipairs({'frame', 'update', 'draw', 'present', 'physics'}) do
      lines[#lines + 1] = name .. '_ms ' .. distribution(rows, i)
    end
    for _, row in ipairs(rows) do
      local values = {phase}
      for _, n in ipairs(row) do values[#values + 1] = string.format('%.6f', n) end
      csv[#csv + 1] = table.concat(values, ',')
    end
  end
  love.filesystem.write('frame-metrics.csv', table.concat(csv, '\n') .. '\n')
  love.filesystem.write('frame-metrics.txt', table.concat(lines, '\n') .. '\n')
end
return M
