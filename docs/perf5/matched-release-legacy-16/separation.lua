-- Diagnostic-only: dense native mirror updated on every physics position read.
local M = {accepted=0,rejected=0,verified=0}
function M.install(verify)
  local native=require('snkrx_native')
  local grid=require('enemy_grid')
  local moved,add=grid.moved,grid.add
  function grid.moved(object)
    moved(object)
    local cache=object.group and object.group._perf5Cloud
    if cache and cache.frame==frame and not cache.dirty then
      if getmetatable(object)==Seeker or getmetatable(object)==EnemyCritter then
        if not native.cloud_move(cache.cloud,object) then cache.dirty=true end
      end
    end
  end
  function grid.add(group,object)
    add(group,object)
    local cache=group._perf5Cloud
    if cache and (getmetatable(object)==Seeker or getmetatable(object)==EnemyCritter) then cache.dirty=true end
  end
  for _,class in ipairs({Seeker,EnemyCritter}) do
    local original=class.steering_separate
    class.steering_separate=function(self,rs,classes,weight)
      local valid=main and main.current and classes==main.current.enemies
      if valid then
        for _,kind in ipairs(classes) do if kind~=Seeker and kind~=EnemyCritter then valid=false; break end end
      end
      if valid then
        local cache=self.group._perf5Cloud
        if not cache then cache={cloud=native.cloud_create()}; self.group._perf5Cloud=cache end
        if cache.frame~=frame or cache.dirty then
          cache.frame,cache.dirty=frame,false
          cache.valid=native.cloud_reset(cache.cloud,self.group,{Seeker,EnemyCritter})
        end
        if cache.valid and native.cloud_separate(cache.cloud,self,rs,classes,weight) then
          M.accepted=M.accepted+1
          if verify then
            local x,y=self.separation_f.x,self.separation_f.y
            original(self,rs,classes,weight)
            assert(x==self.separation_f.x and y==self.separation_f.y,'Dense separation state/order differs at '..frame)
            M.verified=M.verified+1
          end
          return
        end
      end
      M.rejected=M.rejected+1
      return original(self,rs,classes,weight)
    end
  end
  local destroy=Group.destroy
  function Group:destroy()
    self._perf5Cloud=nil
    return destroy(self)
  end
end
return M
