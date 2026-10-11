-- Prototype only: complete common-update/tween/movement in one native call.
local P = {accepted=0, rejected=0}
function P.install(scalar)
  local native = require('snkrx_native')
  local init, update = HitParticle.init, HitParticle.update
  local common, tween, triggerUpdate = HitParticle.update_game_object, math.cubic_in_out, Trigger.update
  function HitParticle:init(args)
    init(self, args)
    local tag, item = next(self.t.triggers)
    self._perf5Tag, self._perf5Tween, self._perf5After = tag,item,item.after
  end
  local function scalarStep(self,dt)
    local timer,tag,item=self.t,self._perf5Tag,self._perf5Tween
    if self.body or self.shape or timer.update~=triggerUpdate or timer.triggers[tag]~=item or
      next(timer.triggers)~=tag or next(timer.triggers,tag)~=nil or
      item.type~='tween' or item.method~=tween or item.target~=self or item.after~=self._perf5After or
      #self.springs.names~=0 or next(self.flashes.trigger.triggers)~=nil or #self.hfx.names~=0 or
      self.spring.v~=0 or self.spring.x~=self.spring.target_x then return false end
    local source,initial=item.source,item.initial_values
    local count=0
    for key in pairs(source) do
      if key~='w' and key~='h' and key~='v' then return false end
      count=count+1
    end
    if count~=3 then return false end
    timer.time=timer.time+dt
    item.timer=item.timer+dt
    local x,y,w,h,v=native.particle_values(dt,self.x,self.y,self.r,item.timer/item.delay,
      initial.w,initial.h,initial.v,source.w,source.h,source.v)
    self.w,self.h,self.v=w,h,v
    if item.timer>item.delay then item.after(); timer.triggers[tag]=nil end
    local flash=self.flashes.trigger; flash.time=flash.time+dt
    if self.hfx.parent and self.hfx.parent.dead then self.hfx.parent=nil end
    self.x,self.y=x,y
    return true
  end
  function HitParticle:update(dt)
    if self.update_game_object == common and
      (scalar and scalarStep(self,dt) or not scalar and native.particle_step(self,dt,tween,triggerUpdate)) then
      P.accepted=P.accepted+1; return
    end
    P.rejected=P.rejected+1
    return update(self, dt)
  end
  P.restore=function() HitParticle.init,HitParticle.update=init,update end
end
return P
