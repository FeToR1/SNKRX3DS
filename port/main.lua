local compat = require('compat')
local profile = require('profile')
local metrics = require('metrics')
local ui = require('port_config').ui == 'New' and require('ui')
local ready, failure, frames = false, nil, 0
local topDrawn, bottomDrawn = false, false
local statusFont
local statusTitle, statusControls
local statusDetails, statusDetailsText
local performance = {update = 0, draw = 0, steps = 0, samples = 0, drawSamples = 0, elapsed = 0}
local function retainedStatus(text)
  if not love.graphics.newTextBatch then return end
  local ok, batch = pcall(love.graphics.newTextBatch, statusFont, text)
  if ok then return batch end
end
local cursorX, cursorY = 200, 112.5
local accumulator = 0
local initialPlayerX, initialPlayerY
local function report(stage)
  local lines = {stage, 'source=upstream/SNKRX', 'ready=' .. tostring(ready),
    'frames=' .. frames, 'top=' .. tostring(topDrawn), 'bottom=' .. tostring(bottomDrawn),
    'fps=' .. tostring(love.timer.getFPS()),
    'state=' .. tostring(main and main.current and main.current.name),
    'audio=' .. (require('audio').available and 'enabled' or 'unavailable'),
    'audio-error=' .. tostring(require('audio').failure or ''), 'postprocessing=disabled',
    'vm=' .. tostring(jit and jit.version or _VERSION),
    'initial-player=' .. tostring(initialPlayerX) .. ',' .. tostring(initialPlayerY),
    'player=' .. tostring(main and main.current and main.current.player and main.current.player.x) .. ',' ..
      tostring(main and main.current and main.current.player and main.current.player.y), failure or ''}
  pcall(love.filesystem.write, 'boot-status.txt', table.concat(lines, '\n') .. '\n')
end
local function guarded(action)
  local ok, reason = xpcall(action, debug.traceback)
  if not ok then failure, ready = tostring(reason), false; report('failed') end
  return ok
end

function love.load()
  local audio = require('audio')
  local ok, result = pcall(require, 'love.audio')
  audio.available, audio.failure = ok, not ok and tostring(result) or nil
  if love.graphics.set3D then love.graphics.set3D(false) end
  statusFont = love.graphics.newFont(12)
  statusTitle = retainedStatus('SNKRX: ORIGINAL / PERF 6')
  statusControls = retainedStatus((audio.available and 'Audio enabled' or 'Audio needs /3ds/dspfirm.cdc') .. '\nD-pad: turn; SELECT: exit\nTouch: pointer; A: click\nSTART: new run')
  report('loading')
  guarded(function()
    compat.install()
    local runtimeRun = love.run
    require('snkrx') -- The upstream main.lua, packed verbatim under another name.
    love.run = runtimeRun
    report('modules-loaded')
    compat.afterModules()
    if require('port_config').native then
      -- The patched stock runtime waits before timer.step. All elapsed time
      -- still reaches the fixed-step accumulator, including graphics waits.
      love._snkrxEarlyFrame = require('native_bridge').beginFrame()
    end
    system.load_state()
    if ui then state.mouse_control = false end -- Stylus controls use the original turn actions.
    gw, gh, sx, sy, ww, wh = 480, 270, 5/6, 5/6, 400, 225
    fixed_dt, refresh_rate, frame, time, msaa = 1/60, 60, 0, 0, 0
    graphics.set_default_filter('nearest', 'nearest', 0)
    input = Input(); input:bind_all()
    random, trigger = Random(), Trigger()
    camera = Camera(gw/2, gh/2)
    mouse, last_mouse, mouse_dt = Vector(0, 0), Vector(0, 0), Vector(0, 0)
    love.mouse = love.mouse or {}
    love.mouse.getPosition = function() return cursorX, cursorY end
    love.mouse.setVisible = function() end
    love.mouse.setGrabbed = function() end
    report('initializing-original')
    init() -- Original asset definitions, characters and main menu.
    require('optimizations').installPreviews()
    if ui then ui.load() end
    initialPlayerX, initialPlayerY = main.current.player.x, main.current.player.y
    profile.install()
    if require('native_bridge').optimizations() then require('perf6').install(require('perf6_config')) end
    ready = true
  end)
  report(ready and 'loaded' or 'failed')
end

function love.update(dt)
  if not ready then return end
  local started = profile.enabled and love.timer.getTime()
  performance.sample = frames%4 == 0
  performance.elapsed = performance.elapsed + dt
  local sampleStarted = performance.sample and love.timer.getTime()
  local steps = 0
  guarded(function()
    if ui then ui.tick(dt) end
    if input.joystick then
      local x = input.joystick:getGamepadAxis('leftx')
      input.gamepad_state.dpleft = x < -0.2 or input.joystick:isGamepadDown('dpleft')
      input.gamepad_state.dpright = x > 0.2 or input.joystick:isGamepadDown('dpright')
    end
    -- Retain elapsed time after slow frames. Limit one rendering batch to six
    -- fixed steps for responsiveness, keeping all remaining work as debt.
    accumulator = accumulator + dt
    while accumulator >= fixed_dt and steps < 6 do
      steps = steps + 1
      frame, time = frame + 1, time + fixed_dt
      if ui then
        local x, y = ui.beforeStep()
        if x then cursorX, cursorY = x, y end
      end
      input:update(fixed_dt); trigger:update(fixed_dt); camera:update(fixed_dt)
      if ui then ui.afterCamera() end
      mouse:set(cursorX/sx, cursorY/sy)
      mouse_dt:set(mouse.x - last_mouse.x, mouse.y - last_mouse.y)
      update(fixed_dt); system.update()
      input.last_key_pressed = nil
      last_mouse:set(mouse.x, mouse.y)
      accumulator = accumulator - fixed_dt
    end
    SNKRX_SIMULATION_DEBT = accumulator
    require('audio').update()
  end)
  frames = frames + 1
  if metrics.enabled and not SNKRX_BENCHMARK and ready then
    local c = main.current
    local enemies, objects, projectiles = 0, 0, 0
    for _, class in ipairs(c.enemies or {}) do enemies = enemies + #(c.main.objects.by_class[class] or {}) end
    for _, group in ipairs({'main','effects','floor','post_main','ui'}) do if c[group] then objects = objects + #c[group].objects end end
    for _, class in ipairs({Projectile, EnemyProjectile}) do projectiles = projectiles + #(c.main.objects.by_class[class] or {}) end
    metrics.sample(c.name .. (c.name == 'arena' and (enemies > 0 and '-enemies' or '-empty') or ''), enemies, objects, projectiles, c.effects and #c.effects.objects or 0)
  end
  if sampleStarted then
    performance.update = performance.update + love.timer.getTime() - sampleStarted
    performance.steps, performance.samples = performance.steps + steps, performance.samples + 1
  end
  profile.frames = frames
  if started then profile.add('loop.update', love.timer.getTime() - started) end
  if profile.enabled and (frames == 120 or frames == 600) then report('running'); profile.report() end
end

function love.draw(screen)
  local started = profile.enabled and love.timer.getTime()
  if ui and ready then
    guarded(function() ui.draw(screen) end)
    if screen == 'bottom' then
      if not bottomDrawn then bottomDrawn = true; report('drawing') end
    else topDrawn = true end
    if started then profile.add('loop.draw.' .. screen, love.timer.getTime() - started) end
    return
  end
  if screen == 'bottom' then
    love.graphics.setFont(statusFont)
    love.graphics.setColor(1, 0.8, 0.2)
    love.graphics.rectangle('line', 1, 1, 318, 238)
    love.graphics.setColor(1, 1, 1)
    if statusTitle then love.graphics.draw(statusTitle, 8, 8)
    else love.graphics.print('SNKRX: ORIGINAL / PERF 4', 8, 8) end
    if failure then love.graphics.printf(failure, 8, 32, 304)
    else
      love.graphics.print('Original Lua running / FPS: ' .. love.timer.getFPS(), 8, 32)
      if performance.elapsed >= 0.5 or not statusDetailsText then
        local enemies, heroes, objects = 0, 0, 0
        local current = main and main.current
        if current and current.player then heroes = 1 + #(current.player.followers or {}) end
        if current then
          for _, name in ipairs({'main', 'effects', 'floor', 'post_main', 'ui'}) do
            if current[name] then objects = objects + #current[name].objects end
          end
        end
        if current and current.enemies and current.main then
          for _, class in ipairs(current.enemies) do enemies = enemies + #(current.main.objects.by_class[class] or {}) end
        end
        statusDetailsText = string.format('Update %.1fms  Draw %.1fms\nTick %.1fms  Steps %.1f\nHeroes %d  Enemies %d  Objects %d\nLua %.1fMB',
          1000*performance.update/math.max(performance.samples, 1),
          1000*performance.draw/math.max(performance.drawSamples, 1),
          1000*performance.update/math.max(performance.steps, 1),
          performance.steps/math.max(performance.samples, 1), heroes, enemies, objects, collectgarbage('count')/1024)
        statusDetails = retainedStatus(statusDetailsText)
        performance.update, performance.draw, performance.steps, performance.samples, performance.drawSamples, performance.elapsed = 0, 0, 0, 0, 0, 0
      end
      if statusDetails then love.graphics.draw(statusDetails, 8, 46)
      else love.graphics.print(statusDetailsText, 8, 46) end
      if statusControls then love.graphics.draw(statusControls, 8, 108)
      else love.graphics.print('Audio enabled\nD-pad: turn; SELECT: exit\nTouch: pointer; A: click\nSTART: new run', 8, 108) end
    end
    if not bottomDrawn then bottomDrawn = true; report(ready and 'drawing' or 'failed') end
    if started then profile.add('loop.draw.bottom', love.timer.getTime() - started) end
    return
  end
  local sampleStarted = performance.sample and love.timer.getTime()
  if ready then
    love.graphics.push()
    guarded(function()
    love.graphics.translate(0, 7)
    love.graphics.scale(5/6)
    draw()
    love.graphics.setColor(1, 1, 1)
    love.graphics.circle('line', cursorX/sx, cursorY/sy, 3)
    topDrawn = true
    end)
    love.graphics.pop()
  end
  love.graphics.setColor(0.2, 0.8, 1)
  love.graphics.rectangle('line', 1, 1, 398, 238)
  if started then profile.add('loop.draw.top', love.timer.getTime() - started) end
  if sampleStarted then
    performance.draw = performance.draw + love.timer.getTime() - sampleStarted
    performance.drawSamples = performance.drawSamples + 1
  end
end

function love.gamepadpressed(_, button)
  if button == 'back' then love.event.quit(); return end
  if not ready then return end
  if button == 'a' then
    if not ui or not ui.confirm() then input.mouse_state.m1 = true end
  end
  if ui and button == 'b' then ui.backPending = {state = main.current, group = main.current.main} end
  if ui and main.current.name ~= 'arena' and (button == 'dpleft' or button == 'dpright') then
    ui.focus = math.max(1, math.min(#ui.buttons, ui.focus + (button == 'dpleft' and -1 or 1)))
  end
  if button == 'start' and main.current:is(MainMenu) then
    guarded(function() main.current.arena_run_button:action() end)
  end
  local mapped = input.index_to_gamepad_button[button]
  if mapped then input.gamepad_state[mapped] = true; input.last_key_pressed = mapped end
end
function love.gamepadreleased(_, button)
  if not ready then return end
  if button == 'a' then input.mouse_state.m1 = false end
  if ui and button == 'a' and ui.pressed and ui.pressed.id == 'confirm' then ui.pressed = nil end
  local mapped = input.index_to_gamepad_button[button]
  if mapped then input.gamepad_state[mapped] = false end
end
function love.touchpressed(id, x, y)
  if ui then
    if ui.press(id, x, y) then return end
    cursorX, cursorY = x*1.5*sx, (y-30)*1.5*sy
    input.mouse_state.m1 = true
    return
  end
  cursorX, cursorY = x*400/320, y*225/240
end
function love.touchmoved(id, x, y)
  if ui then
    ui.move(id, x, y)
    if ui.fallback then cursorX, cursorY = x*1.5*sx, (y-30)*1.5*sy end
  else cursorX, cursorY = x*400/320, y*225/240 end
end
function love.touchreleased(id, x, y)
  if ui then
    if not ui.release(id, x, y) then input.mouse_state.m1 = false end
  end
end
function love.quit()
  pcall(require('audio').stop)
  if ready then pcall(system.save_state) end
  pcall(require('metrics').report)
  report('quit')
end
require('metrics').install()
