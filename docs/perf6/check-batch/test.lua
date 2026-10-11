-- Test-only reference pairing and deterministic image fixture.
local T={frames=0}
function T.install()
  local load=love.load
  function love.load(...)
    load(...)
    local ok,err=xpcall(function()
      local P=require('perf6')
      for i=1,500 do
        local a,b=love.math.newRandomGenerator(i),love.math.newRandomGenerator(500+i)
        for j=1,i%13 do a:random() end
        local state=a:getState()
        assert(#state==18 and state:match('^0x%x+$'),'Invalid serialized RNG state')
        b:setState(state)
        assert(a:random()==b:random(),'RNG state round trip mismatch')
      end
      if P.objects then
        local oldRandom,clock=random,love.timer.getTime
        love.timer.getTime=function() return 23.75 end
        for trial=1,160 do
          local a,b=Group():no_camera(),Group():no_camera()
          random=Random(327+trial)
          local args={group=a,x=trial*.3,y=-trial*.7,color=fg[0]}
          if trial%2==0 then args.v=trial*3;args.r=trial/9;args.w=3+trial/200;args.h=2.5;args.duration=.12+trial/500 end
          local slow=setmetatable({},HitParticle);P.referenceInit(slow,args)
          local expected=random.generator:getState()
          random=Random(327+trial);local copy=table.shallow_copy(args);copy.group=b
          local fast=HitParticle(copy)
          assert(random.generator:getState()==expected,'Construction RNG mismatch trial '..trial..' expected='..expected..' actual='..random.generator:getState()..' tag='..tostring(fast._p6Tag)..' id='..tostring(slow.id)..'/'..tostring(fast.id))
          assert(next(slow.t.triggers)==fast._p6Tag,'Tween tag mismatch')
          assert(slow.id==fast.id,'UID mismatch')
          local ticks=0
          while #a.objects>0 and ticks<120 do
            local dt=ticks%7==0 and .031 or ticks%3==0 and .009 or 1/60
            a:update(dt);b:update(dt);ticks=ticks+1
            for _,key in ipairs({'x','y','r','w','h','v','duration','dead'}) do
              assert(slow[key]==fast[key],key..' mismatch trial '..trial..' tick '..ticks..': '..tostring(slow[key])..' / '..tostring(fast[key]))
            end
            assert(#a.objects==#b.objects,'Death tick mismatch')
            require('optimizations').ensureCells(a);require('optimizations').ensureCells(b)
            assert(a._cellSnapshot.count==b._cellSnapshot.count and a._cellSnapshot.cellSize==b._cellSnapshot.cellSize,'Cell snapshot metadata')
            for cx,column in pairs(a.cells) do for cy,bucket in pairs(column) do
              assert(b.cells[cx] and b.cells[cx][cy] and #bucket==#b.cells[cx][cy],'Deferred cell indexing mismatch')
            end end
          end
          assert(ticks<120,'Particle did not expire')
          assert(slow.t.time==fast.t.time and slow.flashes.trigger.time==fast.flashes.trigger.time,'Final timer clocks')
          assert(next(fast.t.triggers)==nil,'Expired tween retained')
          a:destroy();b:destroy()
        end
        -- Dynamic mutation materializes the complete original timer state.
        local a=Group():no_camera();local object=HitParticle{group=a,x=1,y=2,duration=.5,r=.3,v=12,w=4}
        a:update(.017);local x=object.x;object:change_color(.5,red[0])
        assert(not rawget(object,'_p6Slot') and object.x==x,'Dynamic timer migration')
        a:update(.3);assert(object.color==red[0],'Delayed color callback after migration')
        a:destroy()
        -- Forced updates, mixed runs, mutation, external references and slot reuse.
        for _,dt in ipairs({0,.009,.05}) do
          local a,b=Group():no_camera(),Group():no_camera()
          random=Random(711);local slow=setmetatable({},HitParticle)
          P.referenceInit(slow,{group=a,x=5,y=6,duration=.04,r=.3,v=10,w=5,force_update=true})
          random=Random(711);local fast=HitParticle{group=b,x=5,y=6,duration=.04,r=.3,v=10,w=5,force_update=true}
          for i=1,6 do
            a:update(dt);b:update(dt)
            for _,key in ipairs({'x','y','w','h','v','dead'}) do assert(slow[key]==fast[key],'Forced update '..key) end
          end
          local oldx=fast.x;HitParticle{group=b,x=99,y=1,duration=.3}
          assert(fast.x==oldx,'Reused slot changed an expired object')
          local transfer=HitParticle{group=b,x=7,y=4,duration=.4};a:add(transfer)
          assert(not rawget(transfer,'_p6Slot') and transfer.x==7,'Group transfer migration')
          local custom=HitParticle{group=b,x=3,y=4,duration=.4}
          local calls=0;custom.update=function(self,step) calls=calls+1;self.x=self.x+step end
          b:update(.01);assert(calls==1 and custom.x==3.01 and not rawget(custom,'_p6Slot'),'Custom update migration')
          local kept=HitParticle{group=b,x=42,y=4,duration=.4};b:destroy()
          assert(kept.x==42 and kept.t and not rawget(kept,'_p6Slot'),'Retained destroyed-group object')
          a:destroy()
        end
        local a=Group():no_camera();local object=HitParticle{group=a,x=10,y=2,duration=.5}
        local update=HitParticle.update;local calls=0
        HitParticle.update=function(self,dt) calls=calls+1;update(self,dt) end
        a:update(.01);HitParticle.update=update
        assert(calls==1 and not rawget(object,'_p6Slot'),'Class update override bypassed')
        a:destroy()
        random=oldRandom;love.timer.getTime=clock
      end
      T.group=Group():no_camera();T.group.camera=nil
      local Decoration=Object:extend();Decoration:implement(GameObject)
      function Decoration:init(args) self:init_game_object(args) end
      function Decoration:draw() graphics.rectangle(self.x,self.y,55,20,3,2,Color(.2,.8,.4,.5)) end
      for i=1,128 do
        HitParticle{group=T.group,x=15+((i-1)%24)*13,y=12+math.floor((i-1)/24)*18,r=i/11,
          w=3+i%9,h=2+i%5,v=0,duration=20,color=Color((i%7)/6,(i%5)/4,(i%3)/2,.2+i%4*.2),
          hidden=i%19==0,parent=i%3==0 and {dead=i%7==0,hfx={hit={f=i%2==0}}} or nil}
        if i==64 then Decoration{group=T.group,x=100,y=70} end
      end
      T.text=Text({{text='[fg]PERF6 [red]ABC [green]123 [bg3]xyz',font=pixul_font,alignment='center'}},global_text_tags)
      T.text:format_text()
      T.dynamic=Text({{text='[blue2]abc[yellow2]123',font=pixul_font}},global_text_tags)
      T.dynamic:format_text()
      love.filesystem.write('benchmark.txt','running\nPERF6 paired particles and image fixture\n')
    end,debug.traceback)
    if not ok then love.filesystem.write('benchmark.txt','failed\n'..err);love.event.quit(1) end
  end
  local update=love.update
  function love.update(dt)
    update(dt);T.frames=T.frames+1
    if T.frames==20 then T.dynamic.lines[1].characters[1].character='Z' end
    if T.frames==35 then
      T.dynamic.lines[1].characters[2]._actions={{draw=function(c)
        T.customCalls=(T.customCalls or 0)+1;graphics.set_color(green[0]);c.r=.15
      end}}
    end
    if T.frames==60 then
      local native=require('snkrx_native')
      for _,screen in ipairs({'top','bottom'}) do
        local bytes,w,h=native.framebuffer(screen)
        love.filesystem.write('perf6-'..screen..'.bgr',bytes)
        love.filesystem.write('perf6-'..screen..'.size',w..','..h)
      end
      local P=require('perf6')
      assert((T.customCalls or 0)>0,'Custom text callback was skipped')
      assert((T.drawOverrideCalls or 0)>0,'Class draw override was bypassed')
      love.filesystem.write('benchmark.txt','complete\nPASS: deterministic particles/primitives/text fixture\npaired_lifetimes='..(P.objects and 160 or 0)..'\nobjects='..tostring(P.objects)..'\ngraphics='..tostring(P.graphics)..'\n')
      love.event.quit()
    end
  end
  function love.draw(screen)
    local P=require('perf6')
    love.graphics.origin();love.graphics.setColor(.1,.15,.2,1);love.graphics.rectangle('fill',0,0,400,240)
    love.graphics.push();love.graphics.translate(1.125,2.375);love.graphics.scale(.97,.95)
    local original=HitParticle.draw
    if T.frames==42 then HitParticle.draw=function(self)
      T.drawOverrideCalls=(T.drawOverrideCalls or 0)+1;return original(self)
    end end
    T.group:draw();HitParticle.draw=original
    for i=1,20 do
      graphics.push(40+i*9,130+i%4*9,i/60,1+i/200,.9)
      graphics.rectangle(40+i*9,130+i%4*9,12+i%5,7+i%3,2,3,Color(.7,.2,.4,.4))
      graphics.pop()
    end
    T.text:draw(155,190,.07,1.1,.9)
    T.dynamic:draw(155,215)
    love.graphics.pop()
  end
end
return T
