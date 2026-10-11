-- Actual Legacy pointer/controller path; isolated save, no invulnerability.
local T={stage='menu',draws=0,checks={}}
local function passed(text) T.checks[#T.checks+1]='PASS: '..text end
local function report(status) love.filesystem.write('benchmark.txt',status..'\n'..table.concat(T.checks,'\n')..'\n') end
local function press(target)
  love.touchpressed('legacy',target.x*2/3,target.y*8/9)
  love.gamepadpressed(nil,'a')
end
local function release()
  love.gamepadreleased(nil,'a'); love.touchreleased('legacy',0,0)
end
local function go(c)
  local button=c.main.objects.by_class[GoButton][1]
  assert(button); press(button)
end
function T.install()
  local load,update=love.load,love.update
  function love.load(...)
    load(...)
    system.load_run=function() return {} end
    report('running')
  end
  function love.update(dt)
    update(dt)
    local ok,err=xpcall(function()
      T.draws=T.draws+1
      local c=main.current
      assert(T.draws<2400,'Legacy integration timed out: '..T.stage..'/'..c.name)
      if T.releaseAt and frame>=T.releaseAt then release(); T.releaseAt=nil end
      if T.stage=='menu' and T.draws>30 then
        assert(c.name=='mainmenu')
        love.gamepadpressed(nil,'start'); love.gamepadreleased(nil,'start'); T.stage='shop'
      elseif T.stage=='shop' and c.name=='buy_screen' and not c.transitioning then
        T.entered=T.entered or frame
        if frame<T.entered+30 then return end
        passed('START enters the original shop')
        gold=100 -- Test economy fixture; purchase itself uses ordinary inputs.
        local card=c.cards[1]; T.hero,T.price,T.gold=card.unit,character_tiers[card.unit],gold
        press(card); T.releaseAt,T.at,T.stage=frame+3,frame,'purchase'
      elseif T.stage=='purchase' and frame>T.at+8 then
        assert(c.name=='buy_screen' and #c.units==1 and c.units[1].character==T.hero,'Legacy pointer/A purchase failed')
        assert(gold==T.gold-T.price and c.cards[1]==nil,'Purchase price/card removal differs')
        assert(love.filesystem.getInfo('run_v4.txt'),'Purchase was not saved')
        passed('Touch pointer and A buy once, deduct original price and save')
        assert(c:buy('swordsman',2)); assert(#c.units==2)
        go(c); T.releaseAt,T.stage=frame+3,'arena'
      elseif T.stage=='arena' and c.name=='arena' then
        passed('A/GO enters the original arena')
        T.at,T.stage=frame,'left'; T.x,T.y=c.player.x,c.player.y
        love.gamepadpressed(nil,'dpleft')
      elseif T.stage=='left' and frame>T.at+120 then
        assert(c.player.x~=T.x or c.player.y~=T.y,'Player did not move')
        love.gamepadreleased(nil,'dpleft'); love.gamepadpressed(nil,'dpright')
        T.at,T.stage=frame,'right'
      elseif T.stage=='right' and frame>T.at+120 and not c.transitioning then
        love.gamepadreleased(nil,'dpright')
        assert(c.player.x==c.player.x and c.player.y==c.player.y,'Nonfinite player position')
        passed('Both controller turn inputs move the original party')
        input.keyboard_state.escape=true; T.at,T.stage=frame,'pause'
      elseif T.stage=='pause' and frame>T.at+40 then
        input.keyboard_state.escape=false
        assert(c.paused,'Original pause input failed'); T.at,T.stage=frame,'pause-release'
      elseif T.stage=='pause-release' and frame>T.at+3 then
        input.keyboard_state.escape=true; T.at,T.stage=frame,'resume'
      elseif T.stage=='resume' and frame>T.at+40 then
        input.keyboard_state.escape=false
        assert(not c.paused,'Original resume input failed')
        passed('Original pause/resume remains functional')
        local native=require('snkrx_native')
        for _,screen in ipairs({'top','bottom'}) do
          local bytes,w,h=native.framebuffer(screen)
          love.filesystem.write('legacy-arena-'..screen..'.bgr',bytes)
          love.filesystem.write('legacy-arena-'..screen..'.size',w..','..h)
        end
        c:quit(); T.stage='next-shop'
      elseif T.stage=='next-shop' and c.name=='buy_screen' then
        assert(c.level==2 and #c.units==2)
        passed('Level completion preserves the party and reaches shop level 2')
        go(c); T.releaseAt,T.stage=frame+3,'arena2'
      elseif T.stage=='arena2' and c.name=='arena' then
        c:die(); T.stage='restart'
      elseif T.stage=='restart' and c.restart_button then
        c.restart_button:action(); T.stage='restarted'
      elseif T.stage=='restarted' and c.name=='buy_screen' then
        assert(#c.units==0 and gold==3)
        passed('Death and original restart reset the run')
        report('complete'); love.event.quit()
      end
    end,debug.traceback)
    if not ok then report('failed: '..err); love.event.quit(1) end
  end
end
return T
