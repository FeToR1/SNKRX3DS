-- Diagnostic archive only. No production behavior is changed by these modes.
local D = require('diagnostic_config')
local guest = love.timer.getTime
local ok, native = pcall(require, 'snkrx_native')
local host = ok and native.host_time or function() return 0 end
local rows, totalSteps, debt = {}, 0, 0
local update, draw
local simulationClock=0
local timeProfile
local function phase(name) if timeProfile then timeProfile.phase=name end end
local function simulate()
  simulationClock=simulationClock+1/60
  update(1/60)
end
local function counted()
  local c=main and main.current
  if not c or not c.main then return 0,0 end
  local enemies = c.enemies and #c.main:get_objects_by_classes(c.enemies) or 0
  local objects=0
  for _, name in ipairs({'main','effects','floor','post_main','ui'}) do
    if c[name] then objects=objects+#c[name].objects end
  end
  return enemies,objects
end
local function maintain()
  local c=main.current
  for _, unit in ipairs(c.player:get_all_units()) do unit.hp=1000000 end
  local enemies=c.main:get_objects_by_classes(c.enemies)
  for i=#enemies+1,D.enemies do
    Seeker{group=c.main,x=c.x1+28+((i-1)%8)*44,y=c.y1+30+(math.floor((i-1)/8)%4)*46,level=c.level}
  end
end
local function setup()
  love.math.setRandomSeed(327)
  if D.game then
    if D.virtualClock then love.timer.getTime=function() return simulationClock end end
    love.load()
    if D.orderedTriggers then
      assert(D.virtualClock and D.policy=='one','Canonical trigger order is an equivalence fixture only')
      -- LuaJIT seeds string hashing independently of the gameplay RNG. The
      -- original pairs(triggers) order is therefore different across processes,
      -- even with a virtual clock and an identical game seed. Canonicalize only
      -- this test fixture, never production or performance measurements.
      local original=Trigger.update
      function Trigger:update(dt)
        local previous=pairs
        pairs=function(t)
          if t~=self.triggers then return previous(t) end
          local keys={};for key in previous(t) do keys[#keys+1]=key end
          table.sort(keys,function(a,b)
            if type(a)==type(b) then return a<b end
            return type(a)<type(b)
          end)
          local i=0
          return function()
            repeat i=i+1 until not keys[i] or t[keys[i]]~=nil
            if keys[i] then return keys[i],t[keys[i]] end
          end,t,nil
        end
        local good,err=pcall(original,self,dt)
        pairs=previous
        if not good then error(err,0) end
      end
    end
    if D.particles then require('particle_prototype').install(D.particleValues) end
    if D.denseSeparation then require('separation_prototype').install(D.verifyDense) end
    assert(main and main.current,'Game initialization failed')
    system.load_run=function() return {} end
    main.current.arena_run_button:action()
    for i=1,90 do simulate() end
    assert(main.current.name=='buy_screen','Shop transition failed')
    gold=100
    for _, unit in ipairs({'vagrant','swordsman','archer','scout'}) do assert(main.current:buy(unit,1)) end
    input.keyboard_state['return']=true
    for i=1,60 do simulate() end
    input.keyboard_state['return']=false; input.keyboard_state.a=true
    assert(main.current.name=='arena','Arena transition failed')
    maintain()
    for i=1,30 do maintain(); simulate() end
    if D.scopes then require('scope_prototype').install(guest) end
    if D.isolate=='physics' then
      local methods=debug.getmetatable(main.current.main.world).__index
      methods.update=function() end
    elseif D.isolate=='effects' then
      main.current.effects.update=function() end
      main.current.effects.draw=function() end
    elseif D.isolate=='timers' then
      Trigger.update=function() end
    elseif D.isolate=='steering' then
      for _, class in ipairs({Player,Seeker,EnemyCritter}) do class.steering_update=function() end end
    end
    for _, group in ipairs({'main','floor','effects','post_main','ui'}) do
      local g=main.current[group]
      if g and g.world then
        local methods=debug.getmetatable(g.world).__index
        if not D.physicsWrapped then
          D.physicsWrapped=true
          local old=methods.update
          methods.update=function(self,...)
            local t=guest(); old(self,...); D.physicsTime=D.physicsTime+guest()-t
          end
        end
      end
    end
  else
    love.graphics.set3D(false)
    D.font=love.graphics.newFont(12)
    if love.graphics.newTextBatch then D.text=love.graphics.newTextBatch(D.font,'SNKRX') end
    if D.mode=='sprites' then D.image=love.graphics.newImage('diagnostic_texture.t3x') end
  end
end
local function graphicsFrame()
  phase('draw')
  local begun=guest()
  local screens=D.mode=='one-screen' and {'top'} or love.graphics.getScreens()
  for _, screen in ipairs(screens) do
    love.graphics.origin(); love.graphics.setActiveScreen(screen); love.graphics.clear(0.05,0.05,0.07,1)
    if D.game then
      if D.isolate=='static' then
        if screen~='bottom' then love.graphics.setColor(.3,.3,.4,1); love.graphics.rectangle('line',4,4,392,232) end
      else
        if D.isolate=='graphics' then
          local commands={}
          for _, name in ipairs({'draw','print','printf','rectangle','circle','ellipse','polygon','line','arc','points'}) do
            commands[name]=love.graphics[name]; love.graphics[name]=function() end
          end
          draw(screen) -- Keep original draw callbacks and their RNG consumption.
          for name,original in pairs(commands) do love.graphics[name]=original end
        else draw(screen) end
      end
    elseif not D.game and screen~='bottom' then
      love.graphics.setColor(.2,.8,.6,1)
      for i=1,D.primitives do
        local x,y=((i-1)%25)*15,(math.floor((i-1)/25)%15)*15
        if D.mode=='sprites' then
          love.graphics.draw(D.image,x,y,0,8/D.image:getWidth(),8/D.image:getHeight())
        elseif D.mode=='particles' then
          love.graphics.push(); love.graphics.translate(x+4,y+2); love.graphics.rotate(i/7+#rows/120)
          love.graphics.rectangle('fill',-4,-2,8,4); love.graphics.pop()
        elseif D.mode=='text' then
          if D.text then love.graphics.draw(D.text,x,y) else love.graphics.print('SNKRX',x,y) end
        else love.graphics.rectangle('fill',x,y,8,8) end
      end
    end
  end
  phase('present')
  local before=guest(); love.graphics.present()
  return before-begun,guest()-before
end
local function export()
  if timeProfile then timeProfile.export() end
  if D.scopes then require('scope_prototype').export() end
  if D.profile~='none' then
    local profile=native.profile_finish()
    local nodes={'id,source,line,name,kind,calls,samples,inclusive_ms,exclusive_ms'}
    for i,n in ipairs(profile.nodes) do
      nodes[#nodes+1]=table.concat({i,n.source:gsub(',',';'),n.line,n.name:gsub(',',';'),n.kind,n.calls,n.samples,n.inclusive_ms,n.exclusive_ms},',')
    end
    love.filesystem.write('call-profile.csv',table.concat(nodes,'\n')..'\n')
    local edges={'parent,child,calls,inclusive_ms'}
    for _,e in ipairs(profile.edges) do edges[#edges+1]=table.concat({e.parent,e.child,e.calls,e.inclusive_ms},',') end
    love.filesystem.write('call-edges.csv',table.concat(edges,'\n')..'\n')
    love.filesystem.write('profile-overhead.txt',string.format('hook_ms=%.6f\nallocations=%d\nfrees=%d\nreallocations=%d\nallocated_bytes=%d\n',profile.hook_ms,profile.allocations,profile.frees,profile.reallocations,profile.allocated_bytes))
  end
  local out={'frame,guest_ms,host_ms,update_ms,draw_ms,present_ms,physics_ms,steps,total_steps,simulation_ms,debt_ms,enemies,objects,lua_mb'}
  if D.probe then out[1]=out[1]..',graphics_wait_ms,native_physics_ms,callback_ms,destroy_ms,callbacks,draw_calls,vertices,b2_step_ms,b2_collide_ms,b2_solve_ms,b2_init_ms,b2_velocity_ms,b2_position_ms,b2_broadphase_ms,b2_toi_ms,b2_bad_bodies,b2_max_angle,b2_max_speed,b2_max_mass,b2_contacts' end
  for i,r in ipairs(rows) do
    local fields={i}; for _,v in ipairs(r) do fields[#fields+1]=string.format('%.6f',v) end
    out[#out+1]=table.concat(fields,',')
  end
  love.filesystem.write('diagnostic.csv',table.concat(out,'\n')..'\n')
  local hasJit, jitModule=pcall(require,'jit')
  local vm=hasJit and jitModule.version or _VERSION
  local jitStatus=hasJit and jitModule.status() or false
  local particles=D.particles and require('particle_prototype')
  local cloud=D.denseSeparation and require('separation_prototype')
  if cloud then love.filesystem.write('dense-correctness.txt','accepted='..cloud.accepted..'\nrejected='..cloud.rejected..'\nverified='..cloud.verified..'\n') end
  love.filesystem.write('diagnostic.txt','complete\nmode='..D.mode..'\npolicy='..D.policy..'\nisolate='..D.isolate..'\nsteps='..totalSteps..'\nlua='.._VERSION..'\nvm='..vm..'\njit='..tostring(jitStatus)..'\n'..(particles and ('particles_accepted='..particles.accepted..'\nparticles_rejected='..particles.rejected..'\n') or ''))
end
function love.run()
  update,draw=love.update,love.draw
  local good,err=xpcall(setup,debug.traceback)
  if not good then love.filesystem.write('diagnostic.txt','failed\n'..err); return function() return 1 end end
  -- Prime target selection / initial deferred 3D change before measured frames.
  for i=1,30 do graphicsFrame(); if D.sleep then love.timer.sleep(.001) end end
  love.filesystem.write('diagnostic.txt','measuring\n')
  local previousG,previousH=guest(),host() or 0
  if D.probe then assert(native.probe); native.probe(true) end
  if D.profile~='none' then assert(native.profile_begin,'Diagnostic runtime required'); native.profile_begin(D.profile,D.interval) end
  if D.timeProfile then timeProfile=require('time_prototype'); timeProfile.start(guest) end
  local previousEnd=previousG
  return function()
    phase('wait')
    if D.earlyFrame and native.begin_frame then native.begin_frame() end
    local current=guest()
    local dt=current-previousEnd; previousEnd=current
    local n=0
    if D.policy=='one' then n=1 else debt=debt+dt; n=math.min(6,math.floor(debt*60)) end
    if D.game and D.isolate~='static' and D.isolate~='updates' then n=math.min(n,D.steps-totalSteps) else n=0 end
    D.physicsTime=0
    local t=guest()
    phase('update')
    if D.game then
      for i=1,n do maintain(); simulate() end
      totalSteps=totalSteps+n
      if D.policy~='one' then debt=debt-n/60 end
    end
    local updateTime=guest()-t
    local drawTime,presentTime=graphicsFrame()
    phase('sleep')
    if D.sleep then love.timer.sleep(.001) end
    phase('housekeeping')
    local enemies,objects=D.game and counted() or 0,0
    if D.game then enemies,objects=counted() end
    local endedG,endedH=guest(),host() or 0
    rows[#rows+1]={1000*(endedG-previousG),1000*(endedH-previousH),1000*updateTime,
      1000*drawTime,1000*presentTime,1000*D.physicsTime,n,totalSteps,totalSteps*1000/60,1000*debt,
      enemies,objects,collectgarbage('count')/1024}
    if D.probe then
      local p=native.probe(); local r=rows[#rows]
      for _,key in ipairs({'wait_ms','physics_ms','callback_ms','destroy_ms','callbacks','draw_calls','vertices','b2_step_ms','b2_collide_ms','b2_solve_ms','b2_init_ms','b2_velocity_ms','b2_position_ms','b2_broadphase_ms','b2_toi_ms','b2_bad_bodies','b2_max_angle','b2_max_speed','b2_max_mass','b2_contacts'}) do r[#r+1]=p[key] or 0 end
    end
    previousG,previousH=endedG,endedH
    if (D.game and n>0 and totalSteps>=D.steps) or #rows>=D.frames then export(); return 0 end
  end
end
