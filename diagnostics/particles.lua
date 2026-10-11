-- Prototype only: complete common-update/tween/movement in one native call.
local P = {accepted=0, rejected=0}
function P.install()
  local native = require('snkrx_native')
  local init, update = HitParticle.init, HitParticle.update
  local common, tween, triggerUpdate = HitParticle.update_game_object, math.cubic_in_out, Trigger.update
  function HitParticle:init(args)
    init(self, args)
    local _, item = next(self.t.triggers)
    self._perf5Tween, self._perf5After = item, item.after
  end
  function HitParticle:update(dt)
    if self.update_game_object == common and native.particle_step(self, dt, tween, triggerUpdate) then
      P.accepted=P.accepted+1; return
    end
    P.rejected=P.rejected+1
    return update(self, dt)
  end
end
return P
