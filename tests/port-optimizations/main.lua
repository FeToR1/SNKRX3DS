local root = love.filesystem.getSource() .. '/../..'
package.path = root .. '/upstream/SNKRX/?.lua;' .. root .. '/upstream/SNKRX/?/init.lua;' .. root .. '/port/?.lua;' .. package.path
require('engine.datastructures.string')
require('engine.datastructures.table')
require('engine.math.math')
require('engine.game.object')
require('engine.graphics.color')
require('engine.game.trigger')
require('engine.game.input')
require('engine.graphics.text')

local originalInputUpdate, originalBind = Input.update, Input.bind
local originalTextUpdate, originalTextDraw, originalSetText = Text.update, Text.draw, Text.set_text
local originalIs = Object.is
local original = Input(); original:bind_all()
originalBind(original, 'confirm', {'space', 'fdown', 'm1'})
originalBind(original, 'turn', {'left', 'dpleft'})
require('optimizations').install()
local optimized = Input(); optimized:bind_all()
optimized:bind('confirm', {'space', 'fdown', 'm1'})
optimized:bind('turn', {'left', 'dpleft'})

local function checkInput()
  for tick = 1, 1200 do
    for _, input in ipairs({original, optimized}) do
      input.keyboard_state.space = tick%11 < 3
      input.keyboard_state.left = tick%17 < 7
      input.mouse_state.m1 = tick%7 < 4
      input.mouse_state.wheel_up = tick%19 == 0
      input.gamepad_state.fdown = tick%13 < 5
      input.gamepad_state.dpleft = tick%23 < 10
      if tick%31 == 0 then input.keyboard_state.space = nil end
    end
    if tick == 400 then
      originalBind(original, 'confirm', {'fdown', 'space'})
      optimized:bind('confirm', {'fdown', 'space'})
    elseif tick == 800 then
      originalBind(original, 'confirm', 'm1')
      optimized:bind('confirm', 'm1')
    end
    originalInputUpdate(original, 1/60); optimized:update(1/60)
    for _, name in ipairs(original.actions) do
      for _, state in ipairs({'pressed', 'down', 'released'}) do
        assert(original[name][state] == optimized[name][state], name .. '.' .. state .. ' at ' .. tick)
      end
    end
  end
end

local function checkTypes()
  local classes = {Object}
  for i = 2, 40 do classes[i] = classes[math.max(1, math.floor(i/2))]:extend() end
  for _, class in ipairs(classes) do
    local instance = setmetatable({}, class)
    for _, target in ipairs(classes) do
      assert(originalIs(instance, target) == instance:is(target), 'Cached ancestry differs for instance')
      assert(originalIs(class, target) == class:is(target), 'Cached ancestry differs for class')
    end
    assert(not instance:is(nil) and not instance:is({}), 'Unexpected ancestry match')
  end
end

local font = {h = 8, get_text_width = function(_, text) return #text*5 end}
local tags = {}
for i = 1, 100 do tags['unused' .. i] = TextTag{draw = function() error('Unused tag ran') end} end
tags.wave = TextTag{
  init = function(c, i) c.phase = i; c.elapsed = 0 end,
  update = function(c, dt) c.elapsed = c.elapsed + dt; c.oy = math.sin(c.phase + c.elapsed) end}
local log = {}
local function record(...) local row = {...}; for i, v in ipairs(row) do row[i] = tostring(v) end; log[#log + 1] = table.concat(row, '|') end
tags.tint = TextTag{draw = function(c, i) record('tint', c.character, i) end}
graphics = {
  push = function(...) record('push', ...) end,
  pop = function() record('pop') end,
  print = function(character, _, ...) record('glyph', character, ...) end,
  set_color = function(color) record('color', color.r, color.g, color.b, color.a) end}
local function data()
  return {{text = '[tint]ABC[wave, tint] def[] ghi', font = font, alignment = 'center'},
    {text = '[tint, tint]jk[wave]lm', font = font, alignment = 'right', height_multiplier = 1.5}}
end
local legacyText, fastText = Text(data(), tags), Text(data(), tags)
local function checkText()
  global_text_tags = tags -- These tags only change offsets/color, as upstream does.
  for tick = 1, 240 do
    if tick == 80 then
      originalSetText(legacyText, data()); fastText:set_text(data())
    elseif tick == 160 then
      -- Cached action tables must still observe a replaced callback.
      tags.tint.actions.draw = function(c, i) record('new tint', c.character, i) end
    elseif tick == 100 then
      for _, text in ipairs({legacyText, fastText}) do text:set_line_height_data(2, 3, 1.8) end
    elseif tick == 120 then
      for _, text in ipairs({legacyText, fastText}) do text:set_alignment(1, 'right') end
    elseif tick == 140 then
      for _, text in ipairs({legacyText, fastText}) do text.lines[1].sx = 0.9; text.lines[1].sy = 1.1 end
    elseif tick == 180 then
      font.h = 11
    end
    originalTextUpdate(legacyText, 1/60); fastText:update(1/60)
    log = {}; originalTextDraw(legacyText, 60, 90, 0.25, 0.8, 1.2)
    local reference = table.concat(log, '\n')
    log = {}; fastText:draw(60, 90, 0.25, 0.8, 1.2)
    assert(reference == table.concat(log, '\n'), 'Text draw/effects differ at ' .. tick)
  end
  global_text_tags = nil
end
local function checkStats()
  local function statsFunction(path)
    local file = assert(io.open(path, 'r'))
    local source = file:read('*a'); file:close()
    local first = assert(source:find('function Unit:calculate_stats(first_run)', 1, true))
    local last = assert(source:find('EffectBar =', first, true))
    Unit = {}
    assert(loadstring(source:sub(first, last - 1)))()
    return Unit.calculate_stats
  end
  local reference = statsFunction(root .. '/upstream/SNKRX/objects.lua')
  local optimizedStats = statsFunction(root .. '/build/patched-objects.lua')
  Player, Seeker, Saboteur, Automaton, EnemyCritter, Critter, Overlord = {}, {}, {}, {}, {}, {}, {}
  class_stat_multipliers = {
    first = {hp = 1.2, dmg = 0.9, aspd = 1.3, area_dmg = 1.4, area_size = 1.1, def = 0.8, mvspd = 1.15},
    second = {hp = 0.85, dmg = 1.25, aspd = 0.7, area_dmg = 0.6, area_size = 1.2, def = 1.35, mvspd = 0.9}}
  local levels = {1, 2, 3, 24, 25, 26, 49, 50, 51, 74, 75, 100, 149, 150, 151, 250, 4999, 5000, 10, 60}
  local buffNames = {'hp_a', 'dmg_a', 'def_a', 'mvspd_a', 'hp_m', 'dmg_m', 'aspd_m',
    'area_dmg_m', 'area_size_m', 'def_m', 'mvspd_m'}
  for _, kind in ipairs({Player, Seeker, Saboteur, Automaton, EnemyCritter, Critter, Overlord}) do
    for _, boss in ipairs({false, true}) do
      for ng = 0, 3 do
        current_new_game_plus = ng
        local function unit()
          return {is = function(_, class) return class == kind end, boss = boss,
            classes = {'first', 'second'}, hp = 7}
        end
        local old, fast = unit(), unit()
        for tick, level in ipairs(levels) do
          old.level, fast.level = level, level
          for i, name in ipairs(buffNames) do
            old['buff_' .. name] = (i < 5 and tick%5 - 2 or 0.5 + tick/10)
            fast['buff_' .. name] = old['buff_' .. name]
          end
          reference(old, tick%7 == 1); optimizedStats(fast, tick%7 == 1)
          for key, value in pairs(old) do
            if type(value) == 'number' then
              assert(value == fast[key], 'Stats differ: ' .. key .. ' level ' .. level .. ' NG ' .. ng)
            end
          end
          -- Same level: hit the cache while buffs, classes and health change.
          for repetition = 1, 3 do
            old.buff_def_a, fast.buff_def_a = repetition*7, repetition*7
            old.buff_mvspd_m, fast.buff_mvspd_m = 0.3 + repetition/10, 0.3 + repetition/10
            old.classes, fast.classes = {'second', 'first', 'second'}, {'second', 'first', 'second'}
            old.hp, fast.hp = 9, 9
            old.base_hp, fast.base_hp = -5, -5
            reference(old, repetition == 3); optimizedStats(fast, repetition == 3)
            for key, value in pairs(old) do
              if type(value) == 'number' then assert(value == fast[key], 'Cached stats differ: ' .. key) end
            end
          end
        end
      end
    end
  end
end
local referenceSeparate
local function checkSteering()
  require('engine.math.vector')
  require('engine.game.physics')
  require('engine.game.steering')
  local originalWander = Physics.wander
  local originalSeparate = Physics.steering_separate
  referenceSeparate = originalSeparate
  local originalSteering, originalForce = Physics.steering_update, Physics.calculate_steering_force
  require('optimizations').installSteering()
  local sequence = 0
  random = {float = function() sequence = sequence + 1; return math.sin(sequence*1.73) end}
  local function actor()
    return {x = 137, y = -91, heading = Vector(0.6, 0.8), side = Vector(-0.8, 0.6),
      wander_target = Vector(16, 32), wander_f = Vector()}
  end
  local old, fast = actor(), actor()
  for tick = 1, 1000 do
    local rs = tick%3 == 0 and 50 or nil
    local distance = tick%7 == 0 and 250 or nil
    local jitter = tick%11 == 0 and 3 or nil
    local weight = tick%13 == 0 and 0.7 or nil
    local r = tick/17
    for _, unit in ipairs({old, fast}) do
      unit.x, unit.y = math.sin(r)*400, math.cos(r)*300
      unit.heading:set(math.cos(r), math.sin(r))
      unit.side:set(-math.sin(r), math.cos(r))
    end
    sequence = tick*2; originalWander(old, rs, distance, jitter, weight)
    sequence = tick*2; Physics.wander(fast, rs, distance, jitter, weight)
    assert(old.wander_target.x == fast.wander_target.x and old.wander_target.y == fast.wander_target.y,
      'Random wander target differs')
    assert(math.abs(old.wander_f.x - fast.wander_f.x) < 1e-10 and
      math.abs(old.wander_f.y - fast.wander_f.y) < 1e-10, 'Wander force differs at ' .. tick)
  end
  local first, second, missing = {}, {}, {}
  local objects = {[first] = {}, [second] = {}}
  for i = 1, 50 do
    local class = i%2 == 0 and first or second
    objects[class][#objects[class] + 1] = {id = i, x = math.sin(i)*70, y = math.cos(i)*70}
  end
  local group = {objects = {by_class = objects}, get_objects_by_class = function(_, class)
    return table.shallow_copy(objects[class] or {}) end}
  old.group, fast.group, old.id, fast.id = group, group, 1, 1
  old.separation_f, fast.separation_f = Vector(), Vector()
  for tick = 1, 200 do
    old.x, old.y = math.sin(tick)*50, math.cos(tick)*50
    fast.x, fast.y = old.x, old.y
    local classes = tick%2 == 0 and {first, second, missing} or {second, first, first}
    originalSeparate(old, 16, classes, 1.2); Physics.steering_separate(fast, 16, classes, 1.2)
    assert(old.separation_f.x == fast.separation_f.x and old.separation_f.y == fast.separation_f.y,
      'Separation order/force differs at ' .. tick)
  end
  -- Exactly coincident neighbors have no direction. Zero divided by zero
  -- previously poisoned Box2D; resolving this case must not consume RNG.
  local coincidentClass = {}
  objects[coincidentClass] = {{id = 2, x = 7, y = -4}, {id = 3, x = 7, y = -4}}
  fast.x, fast.y = 7, -4
  local rngBefore = sequence
  Physics.steering_separate(fast, 16, {coincidentClass}, 1.2)
  assert(fast.separation_f.x == 0 and fast.separation_f.y == 0 and sequence == rngBefore,
    'Coincident separation must stay finite without consuming RNG')
  local zero = Vector():truncate(0)
  assert(zero.x == 0 and zero.y == 0, 'Zero vector with zero limit must stay finite')
  local function steerable(reference)
    local actor = setmetatable({steerable = true, vx = 0, vy = 0}, {__index = Physics})
    random = {float = function() return 0.7 end}
    actor:set_as_steerable()
    if reference then actor.calculate_steering_force = originalForce end
    actor.get_velocity = function(self) return self.vx, self.vy end
    actor.set_velocity = function(self, x, y) self.vx, self.vy = x, y end
    actor.apply_force = function(self, x, y) self.fx, self.fy = x, y end
    return actor
  end
  old, fast = steerable(true), steerable(false)
  local forces = {'seek_f', 'flee_f', 'pursuit_f', 'evade_f', 'wander_f', 'path_follow_f',
    'separation_f', 'alignment_f', 'cohesion_f', 'apply_force_f', 'apply_impulse_f'}
  local flags = {'seeking', 'fleeing', 'pursuing', 'evading', 'wandering', 'path_following',
    'separating', 'aligning', 'cohesing', 'applying_force', 'applying_impulse'}
  for tick = 1, 400 do
    for _, actor in ipairs({old, fast}) do
      actor.steering_enabled = tick%19 ~= 0
      actor.mass, actor.max_f, actor.max_v = 0.5 + tick%7, 50 + tick%17, 5 + tick%37
      actor.vx, actor.vy = tick%13 == 0 and 0 or math.sin(tick)*150, tick%13 == 0 and 0 or math.cos(tick)*180
      for i, name in ipairs(forces) do actor[name]:set(math.sin(tick+i)*120, math.cos(tick-i)*80) end
      for i, name in ipairs(flags) do actor[name] = tick%5 ~= i%5 end
    end
    originalSteering(old, 1/60); Physics.steering_update(fast, 1/60)
    for _, name in ipairs({'steering_force', 'applied_force', 'applied_impulse', 'heading', 'side', 'apply_force_f'}) do
      assert(old[name].x == fast[name].x and old[name].y == fast[name].y, 'Steering vector differs: ' .. name .. ' at ' .. tick)
    end
    for _, name in ipairs({'vx', 'vy', 'fx', 'fy'}) do assert(old[name] == fast[name], 'Steering output differs: ' .. name) end
    for _, name in ipairs(flags) do assert(old[name] == fast[name], 'Steering flag differs: ' .. name) end
  end
  fast = steerable(false)
  fast.mass, fast.max_f, fast.max_v = 1, 0, 0
  Physics.steering_update(fast, 1/60)
  assert(fast.vx == 0 and fast.vy == 0 and fast.fx == 0 and fast.fy == 0,
    'Stationary steering with zero limits must remain finite')
end
local function checkEnemyGrid()
  Seeker, EnemyCritter = Object:extend(), Object:extend()
  Seeker:implement(Physics); EnemyCritter:implement(Physics)
  local group = Group()
  group.world = {update = function() end}
  local classes = {Seeker, EnemyCritter}
  main = {current = {enemies = classes}}
  local nextId = 0
  local function addEnemy(class, x, y)
    nextId = nextId + 1
    local body = {x = x, y = y, getPosition = function(self) return self.x, self.y end}
    return group:add(setmetatable({id = nextId, x = x, y = y, body = body,
      separation_f = Vector(), update = function() end, destroy = function() end}, class))
  end
  for i = 1, 80 do addEnemy(i%2 == 0 and Seeker or EnemyCritter, math.sin(i)*250, math.cos(i)*180) end
  for tick = 1, 160 do
    frame = 1000 + tick
    main.current.enemies = tick%3 == 0 and {EnemyCritter, Seeker, Seeker} or classes
    for index, object in ipairs(group.objects) do
      object.body.x = math.sin(tick/19 + index)*250
      object.body.y = math.cos(tick/23 - index)*180
      -- Some actors move without querying (pushed/stunned enemies).
      if index%3 == 0 then object:get_position() else object:update_position() end
      if index%5 ~= 0 then
        referenceSeparate(object, 16, main.current.enemies, 0.9)
        local x, y = object.separation_f.x, object.separation_f.y
        object:steering_separate(16, main.current.enemies, 0.9)
        assert(x == object.separation_f.x and y == object.separation_f.y, 'Spatial separation differs at ' .. tick .. '/' .. index)
      end
      if index == 20 and tick%11 == 0 then addEnemy(Seeker, object.x + 4, object.y - 3) end
    end
    if tick%7 == 0 then
      group.objects[2].dead = true
      group:update(1/60)
    end
  end
  -- Switching frames must drop dead entries and rebuilding a small population
  -- must use the original list path, rather than returning stale neighbors.
  main = nil
end
local function checkBars()
  require('engine.game.parent')
  require('engine.game.springs')
  require('engine.game.flashes')
  require('engine.game.hitfx')
  require('engine.math.spring')
  fg = {[0] = Color(1, 1, 1, 1)}
  local id = 0
  random.uid = function() id = id + 1; return id end
  local source = assert(io.open(root .. '/upstream/SNKRX/objects.lua', 'r'))
  local contents = source:read('*a'); source:close()
  local first = assert(contents:find('EffectBar = Object:extend()', 1, true))
  assert(loadstring(contents:sub(first)))()
  local updates = {[HPBar] = HPBar.update, [EffectBar] = EffectBar.update}
  require('optimizations').installBars()
  for _, class in ipairs({HPBar, EffectBar}) do
    local oldParent = {x = 0, y = 0, r = 0, sx = 1, sy = 1}
    local fastParent = table.shallow_copy(oldParent)
    local old, fast = class{parent = oldParent}, class{parent = fastParent}
    old.t.time, fast.t.time, old.flashes.trigger.time, fast.flashes.trigger.time = 0, 0, 0, 0
    for tick = 1, 150 do
      for _, bar in ipairs({old, fast}) do
        bar.parent.x, bar.parent.y, bar.parent.r = math.sin(tick)*20, math.cos(tick)*30, tick/17
        if tick == 40 then bar.spring:pull(0.3) end
        if tick == 55 then bar.t:after(0.1, function() bar.hidden = false end, 'bar-test') end
        if tick == 85 then bar.flashes:add('test'); bar.flashes.test:flash(0.15) end
        if tick == 120 then bar.spring.x, bar.spring.v = bar.spring.target_x, 0 end
        if tick == 150 then bar.parent.dead = true end
      end
      updates[class](old, 1/60); fast:update(1/60)
      for _, key in ipairs({'x', 'y', 'r', 'sx', 'sy', 'hidden', 'dead'}) do assert(old[key] == fast[key], 'Bar differs: ' .. key) end
      assert(old.t.time == fast.t.time and old.flashes.trigger.time == fast.flashes.trigger.time, 'Bar timer clock differs')
      assert(old.spring.x == fast.spring.x and old.spring.v == fast.spring.v, 'Bar spring differs')
      if old.flashes.test then assert(old.flashes.test.f == fast.flashes.test.f, 'Bar flash differs') end
      assert((old.parent == nil) == (fast.parent == nil), 'Bar parent lifetime differs')
    end
  end
end
local function checkGeometry()
  require('engine.math.polygon')
  require('engine.math.rectangle')
  require('engine.math.circle')
  require('engine.game.gameobject')
  require('engine.game.springs')
  require('engine.game.flashes')
  require('engine.game.hitfx')
  require('engine.math.spring')
  local nextId = 0
  random.uid = function() nextId = nextId + 1; return nextId end
  local originalUpdate, originalPosition = GameObject.update_game_object, Physics.get_position
  assert(loadfile(root .. '/build/patched-gameobject.lua'))()
  local optimizedUpdate = GameObject.update_game_object
  require('optimizations').installPhysics()
  local world = love.physics.newWorld()
  local function actor(position)
    local body = love.physics.newBody(world, 30, 40, 'dynamic')
    local animation = {}; GameObject.init_game_object(animation, {})
    return {body = body, fixture = love.physics.newFixture(body, love.physics.newRectangleShape(12, 8)),
      shape = Rectangle(30, 40, 12, 8), x = 30, y = 40, t = animation.t, springs = animation.springs,
      flashes = animation.flashes, hfx = animation.hfx, spring = animation.spring, get_position = position,
      update_physics = Physics.update_physics, update_position = Physics.update_position,
      steering_update = Physics.steering_update}
  end
  local old, fast = actor(originalPosition), actor(Physics.get_position)
  for tick = 1, 400 do
    for _, unit in ipairs({old, fast}) do
      unit.body:setPosition(math.sin(tick/20)*200, math.cos(tick/15)*200)
      unit.body:setAngle(tick/30)
      if tick == 80 then
        unit.fixture:destroy()
        unit.fixture = love.physics.newFixture(unit.body, love.physics.newPolygonShape(0, -10, -10, 8, 10, 8))
      elseif tick == 150 then
        unit.fixture:destroy()
        unit.fixture = love.physics.newFixture(unit.body, love.physics.newPolygonShape(-10, -6, 0, -12, 10, -6, 8, 8, -8, 8))
      elseif tick == 200 then
        unit.shape = Polygon({unit.fixture:getShape():getPoints()})
      elseif tick == 250 then
        -- Re-enter the rectangle path after a ten-coordinate polygon.
        unit.shape = Rectangle(30, 40, 12, 8)
      elseif tick == 300 then
        unit.fixture:destroy()
        unit.fixture = love.physics.newFixture(unit.body, love.physics.newRectangleShape(18, 7))
      elseif tick == 350 then
        unit.shape = Circle(unit.x, unit.y, 10)
      end
    end
    originalUpdate(old, 1/60); optimizedUpdate(fast, 1/60)
    assert(old.x == fast.x and old.y == fast.y, 'Body synchronization differs')
    for _, key in ipairs({'x', 'y', 'cx', 'cy'}) do
      assert(old.shape[key] == fast.shape[key], 'Shape ' .. key .. ' differs')
    end
    if old.shape.vertices then
      assert(#old.shape.vertices == #fast.shape.vertices, 'World vertex count differs at ' .. tick)
      for i, value in ipairs(old.shape.vertices) do
        assert(value == fast.shape.vertices[i], 'World vertex differs at ' .. tick)
      end
    end
  end
  world:destroy()
end
local function checkAnimations()
  local optimizedUpdate = GameObject.update_game_object
  assert(loadfile(root .. '/upstream/SNKRX/engine/game/gameobject.lua'))()
  local originalUpdate = GameObject.update_game_object
  GameObject.update_game_object = optimizedUpdate
  local function actor()
    local object = {}
    GameObject.init_game_object(object, {})
    object.t.time, object.flashes.trigger.time = 0, 0
    object.events = {}
    return object
  end
  local old, fast = actor(), actor()
  for tick = 1, 240 do
    for _, actor in ipairs({old, fast}) do
      if tick == 20 then
        actor.t:after(0.1, function() actor.events[#actor.events+1] = 'after' end, 'animation-test')
        actor.hfx:add('hit', 1, 100, 10, 0.15)
        actor.hfx:use('hit', 0.2)
      end
      if tick == 55 then
        actor.spring:pull(0.3)
        actor.t:every(0.05, function() actor.events[#actor.events+1] = 'every' end, 3, nil, 'animation-repeat')
      end
      if tick == 90 then actor.hfx:use('hit', 0.15, nil, nil, 0.1) end
      if tick == 150 then actor.spring:animate(2) end
      if tick == 240 then actor.dead = true end
    end
    originalUpdate(old, 1/60); optimizedUpdate(fast, 1/60)
    assert(old.t.time == fast.t.time and old.flashes.trigger.time == fast.flashes.trigger.time, 'Animation clocks differ')
    assert(table.concat(old.events, ',') == table.concat(fast.events, ','), 'Animation callbacks differ')
    assert(old.spring.x == fast.spring.x and old.spring.v == fast.spring.v, 'Main spring differs')
    if old.hfx.hit then
      assert(old.hfx.hit.x == fast.hfx.hit.x and old.hfx.hit.f == fast.hfx.hit.f, 'Hit animation differs')
      assert(old.springs.hit.x == fast.springs.hit.x and old.springs.hit.v == fast.springs.hit.v, 'Hit spring differs')
    end
    assert((old.hfx.parent == nil) == (fast.hfx.parent == nil), 'Hit animation parent lifetime differs')
  end
end
local function checkGroups()
  mlib = require('engine.external.mlib')
  require('engine.math.circle')
  require('engine.game.group')
  local originalList, originalQuery, originalUpdate = Group.get_objects_by_classes, Group.get_objects_in_shape, Group.update
  assert(loadfile(root .. '/build/patched-group.lua'))()
  require('optimizations').installGroups()
  local first = Object:extend()
  local second = first:extend()
  local third = Object:extend()
  local group = Group()
  for i = 1, 54 do
    local class = i%3 == 0 and first or i%3 == 1 and second or third
    local x, y = math.sin(i)*180, math.cos(i)*130
    group:add(setmetatable({id = i, x = x, y = y, shape = Rectangle(x, y, 8, 12), update = function() end}, class))
  end
  group:update(1/60)
  local function same(old, fast)
    assert(#old == #fast, 'Group result count differs')
    for i = 1, #old do assert(old[i] == fast[i], 'Group result order differs') end
  end
  for tick = 1, 200 do
    local classes = tick%3 == 0 and {} or tick%2 == 0 and {first, second, third} or {second, first, first}
    local x, y = math.sin(tick/13)*130, math.cos(tick/17)*90
    local shape = tick%2 == 0 and Circle(x, y, 20 + tick%80) or Rectangle(x, y, 30 + tick%80, 40, tick/15)
    local excluded = tick%3 == 0 and nil or {group.objects[1], group.objects[20]}
    same(originalList(group, classes), group:get_objects_by_classes(classes))
    same(originalQuery(group, shape, classes, excluded), group:get_objects_in_shape(shape, classes, excluded))
  end
  -- Full containment, disjoint bounds, partial intersections and tangencies.
  for tick = 1, 2000 do
    local polygon = Rectangle(math.sin(tick)*200, math.cos(tick)*150,
      2 + tick%65, 3 + tick%43, tick/17)
    local circle = Circle(math.cos(tick/3)*190, math.sin(tick/7)*180, tick%220)
    local fast = require('optimizations').circleQuery(circle, polygon)
    if fast == nil then fast = polygon:is_colliding_with_circle(circle) end
    assert((not not fast) == (not not polygon:is_colliding_with_circle(circle)), 'Circle query differs at ' .. tick)
  end
  for _, offset in ipairs({-0.00001, 0, 0.00001}) do
    local polygon = Rectangle(0, 0, 10, 10)
    local circle = Circle(15 + offset, 0, 10)
    local fast = require('optimizations').circleQuery(circle, polygon)
    if fast == nil then fast = polygon:is_colliding_with_circle(circle) end
    assert((not not fast) == (not not polygon:is_colliding_with_circle(circle)), 'Circle tangency differs')
  end
  -- Queries made from inside updates must see the preceding snapshot, even
  -- after earlier objects moved or died. New spawns and NaNs follow upstream.
  local function lifecycle(update)
    local g, log, nextId = Group(), {}, 0
    local actorClass = Object:extend()
    local query = Circle(0, 0, 110)
    local function add(x, y)
      nextId = nextId + 1
      local object = setmetatable({id = nextId, x = x, y = y, shape = Rectangle(x, y, 8, 12)}, actorClass)
      function object:update()
        self.x, self.y = self.x + 11, self.y - 7
        self.shape:move_to(self.x, self.y)
        local ids = {}
        for _, target in ipairs(g:get_objects_in_shape(query, {actorClass})) do ids[#ids+1] = target.id end
        log[#log+1] = self.id .. ':' .. table.concat(ids, ',')
        if self.id == 1 and nextId < 6 then add(30, 40) end
        if self.id == 2 and self.x > 50 then self.dead = true end
      end
      function object:destroy() log[#log+1] = 'dead:' .. self.id end
      return g:add(object)
    end
    add(0, 0); add(10, 10); add(-70, 100)
    local invalid = add(0/0, 0)
    invalid.update = function() end
    for tick = 1, 35 do
      update(g, 1/60)
      -- The queries use the new shape position with the previous cell mapping.
      g.objects[1].x = g.objects[1].x - 5
      g.objects[1].shape:move_to(g.objects[1].x, g.objects[1].y)
      if tick == 13 then g.cell_size = 32 end
      for _, object in ipairs(g:get_objects_in_shape(query, {actorClass})) do log[#log+1] = 'after:' .. object.id end
    end
    return table.concat(log, '\n')
  end
  assert(lifecycle(originalUpdate) == lifecycle(Group.update), 'Deferred group index changed lifecycle/query order')
end
function love.load()
  local ok, reason = xpcall(function()
    local watched = setmetatable({}, {__mode = 'v'})
    do
      local group = {objects = {{x = 0, y = 0}}, cell_size = 64}
      group.objects[1].group = group
      require('optimizations').snapshotCells(group)
      watched[1] = group
    end
    collectgarbage('collect'); collectgarbage('collect')
    assert(watched[1] == nil, 'Spatial snapshots retain completed groups through weak-key value cycles')
    checkTypes(); checkInput(); checkText(); checkSteering(); checkGeometry(); checkAnimations(); checkGroups(); checkEnemyGrid(); checkBars(); checkStats()
    -- Execute the actual upstream selection block as the reference.
    local sourceFile = assert(io.open(root .. '/upstream/SNKRX/player.lua', 'r'))
    local source = sourceFile:read('*a'); sourceFile:close()
    local block = assert(source:match('(    local target_distance = 10%.4.-)    if p then'))
    local reference = assert(loadstring('return function(self)\n' .. block .. '\nreturn p end'))()
    local lookup = require('optimizations').followPoint
    local parent = {x = 3, y = 7, previous_positions = {}}
    for tick = 1, 300 do
      frame = tick
      parent.x, parent.y = math.sin(tick/15)*40, math.cos(tick/21)*40
      table.insert(parent.previous_positions, 1, {x = parent.x, y = parent.y, r = tick/20})
      if #parent.previous_positions > 256 then parent.previous_positions[257] = nil end
      -- Unordered/repeated queries, insufficient history and a zero distance.
      for _, index in ipairs({6, 1, 4, 0, 2, 3, 5, 20, 1}) do
        assert(reference{parent = parent, follower_index = index} == lookup(parent, 10.4*index),
          'Follower selection differs at tick ' .. tick .. ', index ' .. index)
      end
    end
    frame = frame + 1
    parent.previous_positions = {{x = parent.x, y = parent.y}, {x = parent.x, y = parent.y}}
    assert(lookup(parent, 0) == nil and lookup(parent, 10.4) == nil, 'Zero length history differs')
  end, debug.traceback)
  local file = assert(io.open(root .. '/build/port-test-result.txt', 'w'))
  file:write(ok and 'PASS: upstream input, text, followers, steering, Box2D geometry, group queries, enemy grid, bars, animations and unit stats (20 sampled levels 1-5000, bosses, NG+, buffs and health reset) match\n' or reason)
  file:close()
  love.event.quit(ok and 0 or 1)
end
