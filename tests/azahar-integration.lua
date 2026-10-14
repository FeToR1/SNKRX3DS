-- Isolated save and automated real UI input; no invulnerability or simulation bypass.
local T = {stage = 'menu', draws = 0, checks = {}}
local function report(status)
  love.filesystem.write('benchmark.txt', status .. '\n' .. table.concat(T.checks, '\n') .. '\n')
end
local function click(id)
  local ui = require('ui'); ui.tick(1)
  for _, b in ipairs(ui.buttons) do
    if b.id == id then
      ui.press('test', b.x+8, b.y+8); ui.release('test', b.x+8, b.y+8)
      T.clickedDraw = T.draws
      return b
    end
  end
  error('Missing UI button: ' .. id)
end
local function passed(message) T.checks[#T.checks+1] = 'PASS: ' .. message; report('running') end
local function hold(id)
  local ui = require('ui'); ui.tick(1)
  for _, b in ipairs(ui.buttons) do
    if b.id == id then
      ui.press('hold-test', b.x+8, b.y+8)
      T.held, T.holdTime = b, love.timer.getTime()
      return
    end
  end
  error('Missing hold target: ' .. id)
end
local function releaseHold()
  require('ui').release('hold-test', T.held.x+8, T.held.y+8)
end
local function capture(name)
  local native = require('snkrx_native')
  for _, screen in ipairs({'top','bottom'}) do
    local bytes, w, h = native.framebuffer(screen)
    love.filesystem.write('ui-' .. name .. '-' .. screen .. '.bgr', bytes)
    love.filesystem.write('ui-' .. name .. '-' .. screen .. '.size', w .. ',' .. h)
  end
  local c = main.current
  local p = c.player
  love.filesystem.write('ui-' .. name .. '-state.txt', table.concat({c.name, 'frame=' .. frame,
    'slow=' .. slow_amount, 'start=' .. tostring(c.start_time), 'camera=' .. camera.x .. ',' .. camera.y .. ',' .. camera.sx .. ',' .. camera.sy,
    'arena=' .. tostring(c.w) .. ',' .. tostring(c.h), 'player=' .. tostring(p and p.x) .. ',' .. tostring(p and p.y),
    'hit/shoot=' .. tostring(p and p.hfx.hit.x) .. ',' .. tostring(p and p.hfx.shoot.x),
    'draw=' .. tostring(T.lastDraw)}, '\n'))
end
function T.install()
  local load, update = love.load, love.update
  function love.load(...)
    load(...)
    local draw = love.draw
    function love.draw(screen)
      draw(screen)
      if screen == 'top' and T.stage == 'team-move' and not T.previewChecked then
        local ok, err = xpcall(function()
          local ui, details = require('ui')
          for i = 1, 30 do
            local name, value = debug.getupvalue(ui.draw, i)
            if name == 'details' then details = value; break end
          end
          assert(details, 'UI detail renderer was not found')
          ui.preview = {character = 'engineer', level = 1}
          local state = random.generator:getState()
          details(main.current)
          assert(random.generator:getState() == state, 'Extra UI preview consumed gameplay RNG')
          T.previewChecked = true; passed('Extra character preview preserves gameplay RNG')
        end, debug.traceback)
        if not ok then report('failed: ' .. err); love.event.quit(1) end
      end
    end
    local drawPlayer = Player.draw
    function Player:draw()
      if main.current.name == 'arena' then
        local x, y = love.graphics.transformPoint(self.x, self.y)
        local ox, oy = love.graphics.transformPoint(self.x+6, self.y+4)
        T.lastDraw = table.concat({self.character, tostring(self.hidden), x, y, ox-x, oy-y, self.shape.w, self.shape.h}, ',')
      end
      return drawPlayer(self)
    end
    local savedLoad = system.load_run
    system.load_run = function() system.load_run = savedLoad; return {} end
    report('running')
  end
  function love.update(dt)
    update(dt)
    local ok, err = xpcall(function()
      T.draws = T.draws+1
      local c = main.current
      if T.draws > 2400 then
        capture('failure')
        local go = c.main and c.main.objects.by_class[GoButton] and c.main.objects.by_class[GoButton][1]
        error('Integration timeout: ' .. T.stage .. '/' .. c.name .. ' slow=' .. slow_amount ..
          ' go=' .. tostring(go and go.selected) .. '/' .. tostring(go and go.transitioning))
      end
      if T.stage == 'menu' and T.draws > 30 then
        assert(c.name == 'mainmenu'); capture('menu'); click('run'); T.stage = 'shop'
      elseif T.stage == 'shop' and c.name == 'buy_screen' and not c.transitioning then
        T.entered = T.entered or frame
        if frame < T.entered+30 then return end
        passed('Touch menu enters the original shop')
        capture('shop')
        gold = 100 -- Isolated test fixture; economy below must use real handlers.
        local ui = require('ui'); ui.tick(1)
        local b = ui.buttons[4]
        T.unit, T.price, T.gold = b.target.unit, character_tiers[b.target.unit], gold
        ui.press('cancel', b.x+8, b.y+8); ui.release('cancel', 319, 239)
        T.stage, T.at = 'cancel-check', frame
      elseif T.stage == 'cancel-check' and frame > T.at+12 and T.draws > (T.clickedDraw or 0)+4 then
        assert(gold == T.gold and #c.units == 0, 'Dragged-off touch bought a hero')
        passed('Touch release outside a card cancels purchase')
        hold('card1'); T.stage = 'hero-hold'
      elseif T.stage == 'hero-hold' and love.timer.getTime() > T.holdTime+.65 then
        local ui = require('ui')
        assert(ui.preview and ui.preview.character == T.unit and ui.pressed.inspected, 'Hero hold did not inspect')
        assert(gold == T.gold and #c.units == 0 and not T.held.target.dead, 'Hero hold bought the card')
        releaseHold(); T.stage, T.at = 'hero-release', frame
      elseif T.stage == 'hero-release' and frame > T.at+12 and T.draws > (T.clickedDraw or 0)+4 then
        assert(gold == T.gold and #c.units == 0, 'Inspect release bought a hero')
        capture('hero-info'); passed('Long hero touch shows top-screen details and release never buys')
        click('info-close'); T.stage, T.at = 'hero-close', frame
      elseif T.stage == 'hero-close' and frame > T.at+12 and T.draws > (T.clickedDraw or 0)+4 then
        click('card1'); T.stage, T.at = 'purchase', frame
      elseif T.stage == 'purchase' and frame > T.at+12 and T.draws > (T.clickedDraw or 0)+4 then
        assert(gold == T.gold-T.price and #c.units == 1 and c.units[1].character == T.unit, 'Touch purchase differs')
        assert(c.cards[1] == nil, 'Purchased card remained available')
        assert(love.filesystem.getInfo('run_v4.txt') or system.load_run().units, 'Purchase was not saved')
        passed('Quick touch buys exactly once, deducts original price, removes card and saves')
        T.locked = c.locked; click('lock'); T.stage, T.at = 'lock', frame
      elseif T.stage == 'lock' and frame > T.at+12 and T.draws > (T.clickedDraw or 0)+4 then
        assert(c.locked ~= T.locked); passed('Touch lock uses original handler')
        T.gold = gold; click('reroll'); T.stage, T.at = 'reroll', frame
      elseif T.stage == 'reroll' and frame > T.at+12 and T.draws > (T.clickedDraw or 0)+4 then
        assert(gold == T.gold-2); passed('Touch reroll costs the original 2 gold')
        local ui = require('ui'); ui.tick(1)
        local b = ui.buttons[4]
        ui.press('first', b.x+8, b.y+8); ui.release('wrong', b.x+8, b.y+8)
        assert(ui.pressed and ui.pressed.id == 'first', 'Wrong touch ID cleared the active touch')
        ui.release('first', 319, 239); passed('Unrelated touch release cannot buy or release another touch')
        assert(c:buy(T.unit, 1))
        T.second = T.unit ~= 'swordsman' and 'swordsman' or 'archer'
        assert(c:buy(T.second, 2)); click('tab-team'); T.stage, T.at = 'team-select', frame
      elseif T.stage == 'team-select' and frame > T.at+12 and T.draws > (T.clickedDraw or 0)+4 then
        click('unit1'); T.stage, T.at = 'team-move', frame
      elseif T.stage == 'team-move' and frame > T.at+12 and T.draws > (T.clickedDraw or 0)+4 then
        capture('team'); click('down'); T.stage, T.at = 'team-moved', frame
      elseif T.stage == 'team-moved' and frame > T.at+12 and T.draws > (T.clickedDraw or 0)+4 then
        assert(c.units[1].character == T.second and c.units[2].character == T.unit, 'Party reorder differs')
        local saved = system.load_run(); assert(saved.units[1].character == T.second, 'Party order not saved')
        passed('Touch reorder changes and saves the original party order')
        click('sell-reserve'); T.stage, T.at = 'reserve-sold', frame
      elseif T.stage == 'reserve-sold' and frame > T.at+12 and T.draws > (T.clickedDraw or 0)+4 then
        assert(c.units[2].reserve[1] == 0 and c.units[2].level == 1, 'Reserve sale differs')
        passed('Touch reserve sale uses the original reserve and price handler')
        c.passives = {{passive = 'centipede', level = 1, xp = 0}}
        for _, name in ipairs(run_passive_pool) do
          if name ~= 'centipede' then c.passives[#c.passives+1] = {passive = name, level = 1, xp = 0} end
          if #c.passives == 9 then break end
        end
        c:set_items(); click('tab-shop'); T.stage, T.at = 'shop-artifacts', frame
      elseif T.stage == 'shop-artifacts' and frame > T.at+12 and T.draws > (T.clickedDraw or 0)+4 then
        hold('shop-artifact1'); T.gold, T.itemXP = gold, c.passives[1].xp; T.stage = 'artifact-hold'
      elseif T.stage == 'artifact-hold' and love.timer.getTime() > T.holdTime+.65 then
        local ui = require('ui')
        assert(ui.preview and ui.preview.passive == 'centipede' and ui.pressed.inspected)
        releaseHold(); T.stage, T.at = 'artifact-release', frame
      elseif T.stage == 'artifact-release' and frame > T.at+12 and T.draws > (T.clickedDraw or 0)+4 then
        assert(gold == T.gold and c.passives[1].xp == T.itemXP, 'Artifact inspection spent gold or XP')
        capture('artifact-info'); passed('Shop shows artifact icons; long touch inspects without buying XP')
        click('tab-items'); T.stage, T.at = 'items', frame
      elseif T.stage == 'items' and frame > T.at+12 and T.draws > (T.clickedDraw or 0)+4 then
        capture('items'); click('items-next'); T.stage, T.at = 'items-page', frame
      elseif T.stage == 'items-page' and frame > T.at+12 and T.draws > (T.clickedDraw or 0)+4 then
        assert(require('ui').itemPage == 1); click('items-prev'); T.stage, T.at = 'items-upgrade', frame
      elseif T.stage == 'items-upgrade' and frame > T.at+12 and T.draws > (T.clickedDraw or 0)+4 then
        T.gold = gold; click('item1'); T.stage, T.at = 'items-xp', frame
      elseif T.stage == 'items-xp' and frame > T.at+12 and T.draws > (T.clickedDraw or 0)+4 then
        assert(gold == T.gold-5 and c.passives[1].xp == 1, 'Item XP price differs')
        click('item1'); T.stage, T.at = 'items-level', frame
      elseif T.stage == 'items-level' and frame > T.at+12 and T.draws > (T.clickedDraw or 0)+4 then
        assert(c.passives[1].level == 2 and c.passives[1].xp == 0, 'Item level differs')
        T.gold = gold; click('sell-item'); T.stage, T.at = 'items-sold', frame
      elseif T.stage == 'items-sold' and frame > T.at+12 and T.draws > (T.clickedDraw or 0)+4 then
        assert(#c.passives == 8 and gold == T.gold+20, 'Item sale price differs')
        passed('Nine-item paging, 5-gold XP, item level-up and original 20-gold sale')
        c.passives = {}; c:set_items(); click('go'); T.stage = 'arena'
      elseif T.stage == 'arena' and c.name == 'arena' then
        passed('Touch GO enters original arena'); T.at = frame; T.stage = 'steer'
        local originalHP = CharacterHP.draw
        function CharacterHP:draw()
          error('Duplicate team HUD was drawn on the upper screen')
        end
        T.originalHP = originalHP
        hold('turn-left')
      elseif T.stage == 'steer' and frame > T.at+120 then
        assert(input.move_left.down and not input.move_right.down, 'Stylus left did not reach upstream input')
        capture('arena')
        require('ui').move('hold-test', 0, 0)
        T.at, T.stage = frame, 'steer-outside'
      elseif T.stage == 'steer-outside' and frame > T.at+12 then
        assert(not input.move_left.down and not input.move_right.down, 'Stylus kept steering outside the buttons')
        local ui = require('ui')
        local right
        for _, b in ipairs(ui.buttons) do if b.id == 'turn-right' then right = b end end
        ui.move('hold-test', right.x+8, right.y+8); T.held = right
        T.at, T.stage = frame, 'steer-right'
      elseif T.stage == 'steer-right' and frame > T.at+120 then
        assert(input.move_right.down and not input.move_left.down, 'Stylus drag did not switch turn direction')
        releaseHold(); T.stage, T.at = 'steer-release', frame
      elseif T.stage == 'steer-release' and frame > T.at+12 and T.draws > (T.clickedDraw or 0)+4 then
        assert(not input.move_left.down and not input.move_right.down, 'Stylus release left steering stuck')
        CharacterHP.draw = T.originalHP
        passed('Stylus holds turn left/right, leaving and releasing stop steering, upper screen excludes team HUD')
        click('classes'); T.stage, T.at = 'classes-draw', frame
      elseif T.stage == 'classes-draw' and frame > T.at+12 and T.draws > (T.clickedDraw or 0)+4 then
        capture('classes'); click('pause'); T.stage, T.at = 'pause', frame
      elseif T.stage == 'pause' and frame > T.at+40 then
        assert(c.paused); capture('options'); click('option1'); T.stage, T.at = 'resumed', frame
      elseif T.stage == 'resumed' and frame > T.at+40 then
        assert(not c.paused); passed('Larger touch options invoke original pause/resume')
        c:quit(); T.stage, T.at = 'clear-banner', frame
      elseif T.stage == 'clear-banner' and frame > T.at+12 and T.draws > (T.clickedDraw or 0)+4 then
        assert(c.arena_clear_text and not c.arena_clear_text.dead)
        capture('arena-clear'); passed('Original level clear displays a large banner on the upper screen')
        T.stage = 'next-shop'
      elseif T.stage == 'next-shop' and c.name == 'buy_screen' then
        assert(c.level == 2 and #c.units == 2); passed('Original level-completion handler returns to shop level 2')
        click('go'); T.stage = 'second-arena'
      elseif T.stage == 'second-arena' and c.name == 'arena' then
        assert(c.level == 2); c:quit(); T.stage = 'third-shop'
      elseif T.stage == 'third-shop' and c.name == 'buy_screen' then
        assert(c.level == 3); click('go'); T.stage = 'third-arena'
      elseif T.stage == 'third-arena' and c.name == 'arena' then
        assert(c.level == 3); c:quit(); T.stage = 'passive-screen'
      elseif T.stage == 'passive-screen' and c.choosing_passives then
        T.at = T.atPassive or T.draws; T.atPassive = T.at
        if T.draws <= T.at+5 then return end
        capture('passives'); T.passive = c.cards[1].passive; click('passive1'); T.stage = 'passive-shop'
      elseif T.stage == 'passive-shop' and c.name == 'buy_screen' then
        assert(c.level == 4 and c.passives[1].passive == T.passive and c.passives[1].level == 1)
        if not T.atShop4 then passed('Original third-level passive choice, transition and save reach level 4'); T.atShop4 = T.draws end
        if T.draws < T.atShop4+15 then return end
        click('go'); T.stage = 'fourth-arena'
      elseif T.stage == 'fourth-arena' and c.name == 'arena' then
        hold('battle-item1'); T.stage = 'battle-artifact-hold'
      elseif T.stage == 'battle-artifact-hold' and love.timer.getTime() > T.holdTime+.65 then
        assert(require('ui').preview.passive == T.passive, 'Battle artifact did not inspect')
        releaseHold(); T.stage, T.at = 'battle-artifact-release', frame
      elseif T.stage == 'battle-artifact-release' and frame > T.at+12 and T.draws > (T.clickedDraw or 0)+4 then
        capture('battle-artifact'); passed('Battle artifact icons support long-touch details on the upper screen')
        love.gamepadpressed(nil, 'b'); love.gamepadreleased(nil, 'b'); T.at = frame; T.stage = 'quick-back'
      elseif T.stage == 'quick-back' and frame > T.at+40 then
        assert(c.paused, 'Quick B press/release was lost'); passed('B tap between fixed steps still pauses')
        click('option1'); T.at = frame; T.stage = 'fourth-die'
      elseif T.stage == 'fourth-die' and frame > T.at+40 then
        assert(not c.paused); c:die(); T.stage = 'restart'
      elseif T.stage == 'restart' and c.restart_button then
        click('restart'); T.stage = 'restarted'
      elseif T.stage == 'restarted' and c.name == 'buy_screen' then
        assert(#c.units == 0 and gold == 3); passed('Death and touch restart reset original run')
        max_units, gold = 12, 1000 -- UI capacity fixture; ordinary shop methods below.
        for _, hero in ipairs({'highlander','beastmaster','cannoneer','chronomancer','spellblade','archer','scout','swordsman','engineer','plague_doctor','cleric','sentry'}) do assert(c:buy(hero, 1)) end
        assert(#c.units == 12); click('tab-team'); T.stage, T.at = 'full-team', T.draws
      elseif T.stage == 'full-team' and T.draws > T.at+5 then
        capture('full-team'); passed('Twelve-hero team layout renders at native screen resolution')
        report('complete'); love.event.quit()
      end
    end, debug.traceback)
    if not ok then report('failed: ' .. err); love.event.quit(1) end
  end
end
return T
