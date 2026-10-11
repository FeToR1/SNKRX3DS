-- Validated particle and drawing adapters behind the native bridge.
local P={objects=false,graphics=false,created=0,migrated=0}
local native
local allowed={group=true,x=true,y=true,r=true,w=true,h=true,v=true,duration=true,color=true,parent=true,id=true,hidden=true,force_update=true}
local numbers={x=1,y=2,r=3,w=4,h=5,v=6,duration=10}
local common={t=true,springs=true,flashes=true,hfx=true,spring=true}
local originalInit,originalUpdate,originalDraw
local function detach(self,components)
  local pool,slot=rawget(self,'_p6Pool'),rawget(self,'_p6Slot')
  local saved=rawget(self,'_p6Final')
  if slot then
    saved={native.p6_get(pool,slot)}
    native.p6_release(pool,slot)
    rawset(self,'_p6Slot',nil);rawset(self,'_p6Pool',nil);rawset(self,'_p6Final',saved)
    for key,index in pairs(numbers) do rawset(self,key,saved[index]) end
  end
  if components and saved then
    P.migrated=P.migrated+1
    local t=Trigger();t.time=saved[8]
    if not self.dead then
      t.triggers[self._p6Tag]={type='tween',timer=saved[7],delay=saved[10],target=self,
        source={w=2,h=2,v=0},initial_values={w=saved[11],h=saved[12],v=saved[13]},
        method=math.cubic_in_out,after=function() self.dead=true end}
    end
    rawset(self,'t',t);rawset(self,'springs',Springs())
    local flashes=Flashes();flashes.trigger.time=saved[9];rawset(self,'flashes',flashes)
    local hfx=HitFX(self);if self.dead then hfx.parent=nil end
    rawset(self,'hfx',hfx);rawset(self,'spring',Spring(1));rawset(self,'_p6Final',nil)
  end
end
function P.installObjects()
  if P.objects then return end
  P.objects=true;native=native or assert(require('native_bridge').optimizations())
  assert(native.p6_pool,'PERF6 native runtime required')
  originalInit,originalUpdate,originalDraw=HitParticle.init,HitParticle.update,HitParticle.draw
  P.referenceInit=originalInit
  local class=HitParticle
  class.__index=function(self,key)
    if numbers[key] and rawget(self,'_p6Slot') then
      return select(numbers[key],native.p6_get(rawget(self,'_p6Pool'),rawget(self,'_p6Slot')))
    end
    if common[key] and rawget(self,'_p6Final') or common[key] and rawget(self,'_p6Slot') then
      detach(self,true);return rawget(self,key)
    end
    return class[key]
  end
  class.__newindex=function(self,key,value)
    if (numbers[key] or common[key]) and rawget(self,'_p6Slot') then detach(self,true) end
    rawset(self,key,value)
  end
  function class:init(args)
    if not args.group or args.group.world or args.duration and args.duration<=0 then return originalInit(self,args) end
    for key in pairs(args) do if not allowed[key] then return originalInit(self,args) end end
    for key,value in pairs(args) do rawset(self,key,value) end
    self.group:add(self)
    local x,y=args.x or 0,args.y or 0
    local timerTime,flashTime=love.timer.getTime(),love.timer.getTime()
    local v=args.v or random:float(50,150)
    local r=args.r or random:float(0,2*math.pi)
    local duration=args.duration or random:float(.2,.6)
    local w=args.w or random:float(3.5,7);local h=args.h or w/2
    self.sx,self.sy=1,1;self.color=args.color or fg[0]
    self._p6Tag=random:uid() -- Same tween tag/RNG position as the original.
    local pool=self.group._p6Pool
    if not pool then pool=native.p6_pool();self.group._p6Pool=pool end
    local slot=native.p6_add(pool,x,y,r,w,h,v,duration,timerTime,flashTime)
    for key in pairs(numbers) do rawset(self,key,nil) end
    rawset(self,'_p6Pool',pool);rawset(self,'_p6Slot',slot)
    P.created=P.created+1
  end
  function class:update(dt)
    if rawget(self,'_p6Slot') then detach(self,true) end -- external direct calls use full behavior
    return originalUpdate(self,dt)
  end
  local ownedUpdate=class.update
  function class:draw()
    if not rawget(self,'_p6Slot') then return originalDraw(self) end
    local x,y,r,w,h=native.p6_get(self._p6Pool,self._p6Slot)
    graphics.push(x,y,r)
    local color=self.color
    if self.parent and not self.parent.dead and self.parent.hfx.hit.f then color=fg[0] end
    graphics.rectangle(x,y,w,h,2,2,color);graphics.pop()
  end
  local groupUpdate,groupDestroy,groupAdd=Group.update,Group.destroy,Group.add
  function Group:add(object)
    -- Re-adding/transferring a live proxy must preserve the public Group API.
    if rawget(object,'_p6Slot') then detach(object,true) end
    return groupAdd(self,object)
  end
  function Group:update(dt)
    if not self._p6Pool then return groupUpdate(self,dt) end
    self.t:update(dt)
    local objects,index=self.objects,1
    while objects[index] do
      local object=objects[index]
      if rawget(object,'_p6Slot') and object.update==ownedUpdate then
        index=native.p6_step_run(self._p6Pool,objects,index,dt,1/refresh_rate,ownedUpdate)
      else
        if rawget(object,'_p6Slot') then detach(object,true) end
        object:update(object.force_update and 1/refresh_rate or dt);index=index+1
      end
    end
    if self.world then self.world:update(dt) end
    native.p6_snapshot(self._p6Pool,self)
    for i=#objects,1,-1 do
      local object=objects[i]
      if object.dead then
        if rawget(object,'_p6Slot') then detach(object,false) end
        if object.destroy then object:destroy() end
        objects.by_id[object.id]=nil
        table.delete(objects.by_class[getmetatable(object)],function(v) return v.id==object.id end)
        table.remove(objects,i)
      end
    end
  end
  function Group:destroy()
    -- Retained outside references remain readable after group destruction.
    for _,object in ipairs(self.objects) do if rawget(object,'_p6Slot') then detach(object,true) end end
    local result=groupDestroy(self);self._p6Pool=nil;return result
  end
end
function P.installGraphics()
  if P.graphics then return end
  P.graphics=true;native=native or assert(require('native_bridge').optimizations())
  local particleDraw=HitParticle.draw
  local groupDraw=Group.draw
  function Group:draw(sfx,sfy)
    if self.camera then self.camera:attach(sfx,sfy) end
    local index=1
    while self.objects[index] do
      local object=self.objects[index]
      if getmetatable(object)==HitParticle and object.draw==particleDraw then
        index=native.p6_draw_run(self.objects,index,HitParticle,fg[0],self._p6Pool,particleDraw)
      else if not object.hidden then object:draw() end;index=index+1 end
    end
    if self.camera then self.camera:detach() end
  end
  local rectangle,rectangle2=graphics.rectangle,graphics.rectangle2
  function graphics.rectangle(x,y,w,h,rx,ry,color,line)
    if color and not line then return native.p6_rect(x-w/2,y-h/2,w,h,rx,ry or rx,color) end
    return rectangle(x,y,w,h,rx,ry,color,line)
  end
  function graphics.rectangle2(x,y,w,h,rx,ry,color,line)
    if color and not line then return native.p6_rect(x,y,w,h,rx,ry or rx,color) end
    return rectangle2(x,y,w,h,rx,ry,color,line)
  end
  function graphics.push(x,y,r,sx,sy)
    x,y,r,sx=x or 0,y or 0,r or 0,sx or 1;sy=sy or sx
    return native.p6_push(x,y,r,sx,sy)
  end
  local textDraw=Text.draw
  local colors={}
  for key,tag in pairs(global_text_tags) do
    local base,shade=key:match('^(%a-)(m?%d+)$')
    if not base then base,shade=key,0 elseif shade:sub(1,1)=='m' then shade=-tonumber(shade:sub(2)) else shade=tonumber(shade) end
    if type(_G[key])=='table' and _G[key][0] then base,shade=key,0 end
    if key=='light_bg' then base,shade='bg',5 end
    local palette=_G[base]
    if type(palette)=='table' and palette[shade] then colors[tag.actions]={color=palette[shade],draw=tag.actions.draw} end
  end
  local glyphCache=setmetatable({},{__mode='k'})
  function Text:draw(x,y,r,sx,sy)
    if self._tagSource~=self.text_tags then return textDraw(self,x,y,r,sx,sy) end
    local packet=self._p6Text
    local signature=self._p6Lines
    local changed=signature~=self.lines
    if not changed and self._p6Chars then
      for i,line in ipairs(self.lines) do
        local saved=self._p6Chars[i]
        if not saved or saved[1]~=line.characters or saved[2]~=line.font.font or saved[3]~=#line.characters then changed=true;break end
      end
    end
    if changed or not packet then
      local rows,chars={},{}
      for i,line in ipairs(self.lines) do
        local font=line.font.font;local cache=glyphCache[font]
        if not cache then cache={};glyphCache[font]=cache end
        chars[i]={line.characters,font,#line.characters}
        for _,c in ipairs(line.characters) do
          local color
          for _,actions in ipairs(c._actions) do
            if actions.draw then
              local known=colors[actions]
              if not known or known.draw~=actions.draw then return textDraw(self,x,y,r,sx,sy) end
              color=known.color
            end
          end
          local glyph=cache[c.character]
          if not glyph then glyph=love.graphics.newTextBatch(font,c.character);cache[c.character]=glyph end
          local draws={}
          for i,actions in ipairs(c._actions) do draws[i]=actions.draw or false end
          rows[#rows+1]={c,glyph,color or false,c.character,draws}
        end
      end
      packet=native.p6_text(rows);self._p6Text=packet;self._p6Lines=self.lines;self._p6Chars=chars
    end
    if not native.p6_text_draw(packet,x,y,r or 0,sx or 1,sy or sx or 1,self.w,self.h,self.white) then
      self._p6Text=nil
      return textDraw(self,x,y,r,sx,sy)
    end
  end
end
function P.install(options)
  if options.batch then assert(require('native_bridge').optimizations()).p6_batch(true) end
  if options.objects then P.installObjects() end
  if options.graphics then P.installGraphics() end
  return P
end
return P
