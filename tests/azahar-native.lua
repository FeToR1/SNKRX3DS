local T = {}
function T.install()
  local load = love.load
  function love.load(...)
    load(...)
    local ok, result = xpcall(function()
      local native = require('snkrx_native')
      -- Load pristine reference classes in their own environment. The live
      -- Physics/Random methods already dispatch to native helpers in this build.
      local reference = setmetatable({}, {__index = _G})
      for _, file in ipairs({'engine/math/random.lua','engine/game/physics.lua','engine/game/steering.lua'}) do
        local chunk = assert(loadstring(love.filesystem.read(file), '@reference/' .. file))
        setfenv(chunk, reference); chunk()
      end
      love.graphics.push(); love.graphics.origin()
      love.graphics.translate(200, 120); love.graphics.scale(1.02, 1.02); love.graphics.translate(-240, -135)
      local px, py = love.graphics.transformPoint(240, 135)
      assert(math.abs(px-200) < .001 and math.abs(py-120) < .001, 'Native point transform destination is incorrect')
      local ix, iy = love.graphics.inverseTransformPoint(px, py)
      assert(math.abs(ix-240) < .001 and math.abs(iy-135) < .001, 'Native inverse point transform is incorrect')
      love.graphics.pop()
      local oldRandom = random
      local particleFixtures,denseFixtures=0,0
      if native.particle_step then
        for _, file in ipairs({'reference-gameobject.lua', 'reference-shared.lua'}) do
          local chunk = assert(loadstring(love.filesystem.read(file), '@reference/' .. file))
          setfenv(chunk, reference); chunk()
        end
        for _,scalar in ipairs({false,true}) do
        local packet=require('particle_prototype')
        if scalar then packet.install(true) end
        for trial = 1, 100 do
          local args = {x=trial*.7, y=-trial*.9, v=trial*4, r=trial/8, duration=.03+trial/1000,
            w=3+trial/100, h=2+trial/200, color=fg[0], id='particle-fixture'}
          local seed=random.generator:getState()
          local slow=reference.HitParticle(table.shallow_copy(args))
          local after=random.generator:getState()
          random.generator:setState(seed)
          local fast=HitParticle(table.shallow_copy(args))
          assert(random.generator:getState()==after, 'Particle construction changed RNG')
          fast.t.time, fast.flashes.trigger.time=slow.t.time, slow.flashes.trigger.time
          local _, item=next(fast.t.triggers)
          fast._perf5Tween, fast._perf5After=item,item.after
          for tick=1,20 do
            local dt=tick%3==0 and .009 or 1/60
            local expected=next(fast.t.triggers)~=nil
            local accepted
            if scalar then
              local before=packet.accepted
              fast:update(dt)
              accepted=packet.accepted>before
            else
              accepted=native.particle_step(fast,dt,math.cubic_in_out,Trigger.update)
              if not accepted then fast:update(dt) end
            end
            assert(accepted==expected, 'Standard particle must use native path until expiry')
            slow:update(dt)
            for _,field in ipairs({'x','y','w','h','v','dead'}) do
              assert(slow[field]==fast[field], 'Particle step differs: '..field..'/'..trial..'/'..tick)
            end
            assert(slow.t.time==fast.t.time and slow.flashes.trigger.time==fast.flashes.trigger.time, 'Particle clocks differ')
            assert((slow.hfx.parent==nil)==(fast.hfx.parent==nil), 'Particle expiry side effect differs')
            assert((next(slow.t.triggers)==nil)==(next(fast.t.triggers)==nil), 'Particle timer expiry differs')
          end
          local custom=HitParticle(table.shallow_copy(args))
          local _, tween=next(custom.t.triggers); custom._perf5Tween,custom._perf5After=tween,tween.after
          custom:change_color(.5, red[0])
          local x,t=custom.x,custom.t.time
          assert(not native.particle_step(custom,1/60,math.cubic_in_out,Trigger.update), 'Multiple timers must fall back')
          assert(custom.x==x and custom.t.time==t, 'Particle rejection mutated state')
        end
        if scalar then packet.restore() end
        particleFixtures=particleFixtures+100
        end
      end
      local a, b = reference.Random(123), reference.Random(123)
      for i = 1, 500 do
        assert(a:uid() == native.uid(b.generator), 'Native UID mismatch at ' .. i)
        assert(a:float() == b:float(), 'Native UID changed RNG consumption')
      end
      local function actor()
        return {x = 137, y = -91, heading = Vector(.6, .8), side = Vector(-.8, .6),
          wander_target = Vector(16, 32), wander_f = Vector()}
      end
      local old, fast = actor(), actor()
      for i = 1, 1000 do
        local radius, distance, jitter, weight = i%3 ~= 0 and 50 or nil,
          i%5 ~= 0 and 100 or nil, i%7 ~= 0 and 20 or nil, i%11 ~= 0 and .7 or nil
        random = a; reference.Physics.wander(old, radius, distance, jitter, weight)
        native.wander(fast, radius, distance, jitter, weight, b.generator)
        for _, field in ipairs({'wander_target', 'wander_f'}) do
          assert(old[field].x == fast[field].x and old[field].y == fast[field].y, 'Native wander mismatch: ' .. field .. '/' .. i)
        end
        assert(old.wandering == fast.wandering)
      end
      assert(a:float() == b:float(), 'Native wander changed RNG consumption')
      local world = love.physics.newWorld(0, 0)
      local body = love.physics.newBody(world, 0, 0, 'dynamic')
      local fixture = love.physics.newFixture(body, love.physics.newRectangleShape(6, 4), 1)
      local original = {body = body, fixture = fixture, shape = Rectangle(0, 0, 6, 4)}
      local shape = Rectangle(0, 0, 6, 4)
      local points = {fixture:getShape():getPoints()}
      for i = 1, 300 do
        body:setPosition(math.sin(i)*80, math.cos(i)*40); body:setAngle(i/17)
        original.x, original.y = body:getPosition()
        original.shape.vertices = {body:getWorldPoints(fixture:getShape():getPoints())}
        original.shape:get_centroid(); original.shape:move_to(original.x, original.y)
        native.rectangle(shape, body, points, original.x, original.y)
        for _, field in ipairs({'x', 'y', 'cx', 'cy'}) do assert(shape[field] == original.shape[field], 'Native rectangle differs: ' .. field) end
        for j = 1, 8 do assert(shape.vertices[j] == original.shape.vertices[j], 'Native rectangle vertex differs') end
      end
      world:destroy()
      local first, second = Object:extend(), Object:extend()
      local group = {objects = {by_class = {[first] = {}, [second] = {}}}}
      setmetatable(group, {__index = Group})
      for i = 1, 60 do
        local class = i%2 == 0 and first or second
        table.insert(group.objects.by_class[class], {id = i, x = math.sin(i)*80, y = math.cos(i)*60})
      end
      old, fast = {group = group, id = 1, separation_f = Vector()}, {group = group, id = 1, separation_f = Vector()}
      local function equal(a, b) return a == b or (a ~= a and b ~= b) end
      for i = 1, 300 do
        old.x, old.y = math.sin(i)*70, math.cos(i)*40; fast.x, fast.y = old.x, old.y
        local classes = i%2 == 0 and {first, second} or {second, first, first}
        reference.Physics.steering_separate(old, 16, classes, .7)
        native.separate(fast, 16, classes, .7, false)
        assert(equal(old.separation_f.x, fast.separation_f.x) and equal(old.separation_f.y, fast.separation_f.y), 'Native separation differs')
        local list = {}
        for _, class in ipairs(classes) do for _, actor in ipairs(group.objects.by_class[class]) do list[#list+1] = actor end end
        native.separate(fast, 16, list, .7, true)
        assert(equal(old.separation_f.x, fast.separation_f.x) and equal(old.separation_f.y, fast.separation_f.y), 'Native flat separation differs')
      end
      -- Dense mirror retains class/list order, duplicate class queries, moved
      -- coordinates and ID equality; unknown ID representations reject safely.
      if native.cloud_create then
      local cloud=native.cloud_create()
      assert(not native.cloud_reset(cloud,group,{first,second}), 'Numeric IDs must use the generic path')
      for _,class in ipairs({first,second}) do
        for _,actor in ipairs(group.objects.by_class[class]) do actor.id=tostring(actor.id) end
      end
      old.id,fast.id='1','1'
      for i=1,200 do
        if i%25==1 then assert(native.cloud_reset(cloud,group,{first,second})) end
        for _,class in ipairs({first,second}) do
          for j,actor in ipairs(group.objects.by_class[class]) do
            actor.x,actor.y=math.sin(i+j)*70,math.cos(i-j)*60
            assert(native.cloud_move(cloud,actor))
          end
        end
        old.x,old.y=math.sin(i/7)*60,math.cos(i/13)*40; fast.x,fast.y=old.x,old.y
        local classes=i%2==0 and {first,second} or {second,first,first}
        reference.Physics.steering_separate(old,16,classes,.7)
        assert(native.cloud_separate(cloud,fast,16,classes,.7))
        assert(old.separation_f.x==fast.separation_f.x and old.separation_f.y==fast.separation_f.y,
          'Dense mirror arithmetic/order differs/'..i)
      end
      cloud=nil; collectgarbage()
      denseFixtures=200
      end
      local flags = {'seeking', 'fleeing', 'pursuing', 'evading', 'wandering', 'path_following', 'separating', 'aligning', 'cohesing'}
      -- Intentional finite-state repair: an exactly coincident neighbor has no
      -- direction. The original 0/0 is not a meaningful collision behavior.
      local overlapping = {id='other', x=12, y=23}
      local finite = {id='self', x=12, y=23, separation_f=Vector()}
      local rng=random.generator:getState()
      native.separate(finite,16,{overlapping},1,true)
      assert(finite.separation_f.x==0 and finite.separation_f.y==0, 'Coincident separation must be finite zero')
      assert(random.generator:getState()==rng, 'Coincident separation consumed RNG')
      finite.max_f=0; finite.steering_force=Vector()
      for _, name in ipairs({'seek_f','flee_f','pursuit_f','evade_f','wander_f','path_follow_f','separation_f','alignment_f','cohesion_f'}) do finite[name]=Vector() end
      native.steering_force(finite)
      assert(finite.steering_force.x==0 and finite.steering_force.y==0, 'Zero force limit corrupted a stationary actor')
      local vectors = {'seek_f', 'flee_f', 'pursuit_f', 'evade_f', 'wander_f', 'path_follow_f', 'separation_f', 'alignment_f', 'cohesion_f'}
      old, fast = {steering_force = Vector()}, {steering_force = Vector()}
      for i = 1, 400 do
        for _, actor in ipairs({old, fast}) do
          actor.max_f = 50+i%17
          for j, flag in ipairs(flags) do actor[flag] = i%5 ~= j%5 end
          for j, vector in ipairs(vectors) do actor[vector] = Vector(math.sin(i+j)*120, math.cos(i-j)*80) end
        end
        reference.Physics.calculate_steering_force(old)
        assert(native.steering_force(fast) == fast.steering_force)
        assert(equal(old.steering_force.x, fast.steering_force.x) and equal(old.steering_force.y, fast.steering_force.y), 'Native force differs')
        for _, flag in ipairs(flags) do assert(old[flag] == fast[flag]) end
      end
      local worlds, actors = {}, {}
      for j = 1, 2 do
        worlds[j] = love.physics.newWorld(0, 0)
        local body = love.physics.newBody(worlds[j], 0, 0, 'dynamic')
        love.physics.newFixture(body, love.physics.newRectangleShape(6, 4), 1)
        local actor = setmetatable({body = body, x = 0, y = 0}, {__index = reference.Physics})
        actor:set_as_steerable(70, 300); actor.mass = 1.3
        actors[j] = actor
      end
      for i = 1, 400 do
        for _, actor in ipairs(actors) do
          actor.x, actor.y = actor.body:getPosition()
          actor.applying_force, actor.applying_impulse = i%3 == 0, i%5 == 0
          actor.apply_force_f:set(math.sin(i)*50, math.cos(i)*30)
          actor.apply_impulse_f:set(math.cos(i)*4, math.sin(i)*3)
          for j, flag in ipairs(flags) do actor[flag] = i%5 ~= j%5 end
          for j, vector in ipairs(vectors) do actor[vector]:set(math.sin(i+j)*120, math.cos(i-j)*80) end
        end
        reference.Physics.steering_update(actors[1], 1/60)
        native.steering_update(actors[2], actors[2].body)
        for _, field in ipairs({'steering_force','applied_force','applied_impulse','apply_force_f','heading','side'}) do
          assert(equal(actors[1][field].x, actors[2][field].x) and equal(actors[1][field].y, actors[2][field].y), 'Batched steering differs: ' .. field .. '/' .. i)
        end
        for j = 1, 2 do worlds[j]:update(1/60) end
        local ax, ay = actors[1].body:getPosition(); local bx, by = actors[2].body:getPosition()
        assert(ax == bx and ay == by, 'Batched Box2D position differs/' .. i)
        ax, ay = actors[1].body:getLinearVelocity(); bx, by = actors[2].body:getLinearVelocity()
        assert(ax == bx and ay == by, 'Batched Box2D velocity differs/' .. i)
      end
      for _, world in ipairs(worlds) do world:destroy() end
      local source = love.filesystem.read('snkrx.lua'):gsub('\r\n', '\n')
      -- The original preview helpers expect the shop's passive list.
      main.current.passives = main.current.passives or {}
      local previewEnvironment = setmetatable({}, {__index = _G})
      local originals = {}
      for _, name in ipairs({'get_character_stat', 'get_character_stat_string'}) do
        local block = assert(source:match('  ' .. name .. ' = function.-\n  end\n'))
        local chunk = assert(loadstring(block .. '\nreturn ' .. name))
        setfenv(chunk, previewEnvironment); originals[name] = chunk()
      end
      local newWorld, created = love.physics.newWorld, {}
      local previewWatch, previewCount = setmetatable({}, {__mode = 'v'}), 0
      love.physics.newWorld = function(...)
        local w = newWorld(...); created[#created+1] = w; return w
      end
      for _, hero in ipairs({'archer','scout','sentry','swordsman','cleric','engineer','chronomancer','plague_doctor'}) do
        assert(character_classes[hero], 'Missing preview hero: ' .. hero)
        for _, level in ipairs({1,3}) do
          for _, stat in ipairs({'dmg','max_hp','v','string'}) do
            local name = stat == 'string' and 'get_character_stat_string' or 'get_character_stat'
            local state = oldRandom.generator:getState(); random = oldRandom
            local succeeded, expected = pcall(originals[name], hero, level, stat)
            assert(succeeded, hero .. '/' .. level .. '/' .. stat .. ': ' .. tostring(expected))
            local after = random.generator:getState()
            created[#created]:destroy()
            local effects = main.current.effects.objects
            effects[#effects].dead, effects[#effects-1].dead = true, true
            random.generator:setState(state)
            assert(_G[name](hero, level, stat) == expected, 'Preview value differs: ' .. hero .. '/' .. level .. '/' .. stat)
            assert(random.generator:getState() == after, 'Preview RNG differs')
            assert(created[#created]:isDestroyed(), 'Preview world was retained')
            assert(effects[#effects].dead and effects[#effects-1].dead and effects[#effects].parent.dead, 'Preview bars were retained')
            previewCount = previewCount+1; previewWatch[previewCount] = effects[#effects].parent
          end
        end
      end
      love.physics.newWorld = newWorld
      main.current.effects:update(0); main.current.effects:update(0)
      collectgarbage('collect'); collectgarbage('collect')
      for i = 1, previewCount do assert(not previewWatch[i], 'Completed preview survives GC/' .. i) end
      random = oldRandom
      return 'PASS: pristine Lua reference vs native: UID/RNG 500; wander/RNG 1000; rectangle 300; separation 300; forces 400; paired Box2D steering 400; preview values/RNG/world destruction/GC 64; particle lifecycle/RNG/fallback '..particleFixtures..'; dense mirror '..denseFixtures
    end, debug.traceback)
    if not ok then love.filesystem.write('benchmark.txt', 'failed: ' .. result .. '\n'); love.event.quit(1); return end
    local draw = love.draw
    function love.draw(screen)
      draw(screen)
      if screen ~= 'top' or T.checked then return end
      T.checked = true
      local passed, err = xpcall(function()
        love.graphics.push(); love.graphics.origin()
        love.graphics.translate(200, 120); love.graphics.scale(1.02, 1.02); love.graphics.translate(-240, -135)
        local px, py = love.graphics.transformPoint(240, 135)
        local batch = love.graphics.newTextBatch(love.graphics.newFont(18), 'transform integrity')
        for i = 1, 100 do
          love.graphics.draw(batch, i, i*2, i/100, .7, .8)
          local tx, ty = love.graphics.transformPoint(240, 135)
          assert(math.abs(tx-px) < .001 and math.abs(ty-py) < .001, 'Text/image transform leaked/' .. i)
        end
        love.graphics.pop()
      end, debug.traceback)
      love.filesystem.write('benchmark.txt', passed and ('complete\n' .. result .. '; 100 retained-text transforms remain balanced\n') or ('failed: ' .. err))
      love.event.quit(passed and 0 or 1)
    end
  end
end
return T
