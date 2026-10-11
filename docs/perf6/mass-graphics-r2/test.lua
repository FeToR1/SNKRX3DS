-- Isolated architecture fixture: one exact 1/60 group step/presentation.
-- These FPS values are NOT measurements of the production simulation loop.
local T={steps=0,updates=0,draw=0,elapsed=0,draws=0,count=256,calls=0,vertices=0}
function T.install()
  local load=love.load
  function love.load(...)
    load(...);random=Random(327);require('snkrx_native').probe(true)
    T.group=Group():no_camera()
    for i=1,T.count do HitParticle{group=T.group,x=10+(i-1)%32*11,y=10+math.floor((i-1)/32)*20,
      r=i/13,w=3+i%7,h=2+i%3,v=0,duration=60,color=Color(i%7/6,i%5/4,i%3/2,.6)} end
    T.text=Text({{text='[fg]Native preparation [red]ABC [blue2]123',font=pixul_font}},global_text_tags)
    T.text:format_text()
    love.filesystem.write('benchmark.txt','running\nPERF6 isolated mass effects\n')
  end
  function love.update(dt)
    local recording=T.steps>=60
    local probe=require('snkrx_native').probe()
    if recording then T.calls=T.calls+probe.draw_calls;T.vertices=T.vertices+probe.vertices end
    if recording then T.elapsed=T.elapsed+dt end
    local start=love.timer.getTime();T.group:update(1/60)
    if recording then T.updates=T.updates+love.timer.getTime()-start end
    T.steps=T.steps+1
    assert(#T.group.objects==T.count,'Isolated fixture changed object count')
    if T.steps==240 then
      local native=require('snkrx_native')
      for _,screen in ipairs({'top','bottom'}) do
        local bytes,w,h=native.framebuffer(screen)
        love.filesystem.write('mass-'..screen..'.bgr',bytes)
        love.filesystem.write('mass-'..screen..'.size',w..','..h)
      end
      local sum=0
      for _,o in ipairs(T.group.objects) do sum=sum+o.x+o.y+o.w+o.h+o.v end
      local result={steps=T.steps,measured_steps=180,count=T.count,simulation_seconds=T.steps/60,
        update_ms_per_step=1000*T.updates/180,draw_ms_per_present=1000*T.draw/180,
        guest_fps=180/T.elapsed,lua_mb=collectgarbage('count')/1024,checksum=sum,
        draw_calls_per_present=T.calls/180,vertices_per_present=T.vertices/180}
      local fields={};for key,value in pairs(result) do fields[#fields+1]='"'..key..'":'..string.format('%.17g',value) end
      love.filesystem.write('mass.json','{'..table.concat(fields,',')..'}\n')
      love.filesystem.write('benchmark.txt','complete\nPERF6 isolated mass effects\n');love.event.quit()
    end
  end
  function love.draw(screen)
    local start=love.timer.getTime()
    love.graphics.origin();love.graphics.clear(.1,.15,.2,1);T.group:draw();T.text:draw(180,210)
    if T.steps>=60 then T.draw=T.draw+love.timer.getTime()-start end
    T.draws=T.draws+1
  end
end
return T
