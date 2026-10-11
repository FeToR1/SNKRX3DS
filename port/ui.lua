-- Console presentation only. All purchases/upgrades/sales use upstream handlers.
local U = {buttons = {}, cache = {}, tab = 'shop', elapsed = 1, focus = 1}
local white = {r = .9, g = .9, b = .9, a = 1}
local yellow = {r = 1, g = .8, b = .3, a = 1}
local function plain(text) return tostring(text or ''):gsub('%b[]', '') end
local function color(c) c = c or white; love.graphics.setColor(c.r, c.g, c.b, c.a or 1) end
local function label(slot, text, x, y, c, large, width)
  text = plain(text)
  local font = large and U.heading or U.font
  local old = U.cache[slot]
  if not old or old.source ~= text or old.basefont ~= font or old.width ~= width then
    old = {source = text, basefont = font, width = width}
    if width and font:getWidth(text) > width then
      font = U.small
      while #text > 1 and font:getWidth(text) > width do text = text:sub(1, -2) end
    end
    old.text, old.font = text, font
    old.batch = love.graphics.newTextBatch and love.graphics.newTextBatch(font, text)
    U.cache[slot] = old
  end
  color(c)
  if old.batch then love.graphics.draw(old.batch, x, y)
  else love.graphics.setFont(old.font); love.graphics.print(old.text, x, y) end
end
local function wrap(text, width, font)
  local lines, line = {}, ''
  for word in plain(text):gmatch('%S+') do
    local nextLine = line == '' and word or line .. ' ' .. word
    if font:getWidth(nextLine) > width and line ~= '' then lines[#lines+1] = line; line = word
    else line = nextLine end
  end
  lines[#lines+1] = line
  return table.concat(lines, '\n')
end
local function add(id, text, x, y, w, h, action, c, target, mouseButton)
  local b = {id = id, text = text, x = x, y = y, w = w, h = h, action = action,
    color = c, target = target, mouseButton = mouseButton}
  U.buttons[#U.buttons+1] = b
  return b
end
local function find(c, class)
  for _, group in ipairs({'main', 'ui'}) do
    local g = c[group]
    if g then
      for _, object in ipairs(g.objects.by_class[class] or {}) do
        if not object.dead then return object end
      end
    end
  end
end
local function buttonTarget(id, text, x, y, w, h, object, mouseButton, c)
  if object then return add(id, text, x, y, w, h, nil, c, object, mouseButton) end
end
function U.load()
  U.font, U.heading = love.graphics.newFont(18), love.graphics.newFont(24)
  U.small = love.graphics.newFont(16)
end
local function modal(c) return c.paused or c.in_tutorial or c.in_credits or c.won end
local function layout(c)
  U.buttons = {}
  U.fallback = false
  U.modal = modal(c)
  if U.modal then
    local choices = {}
    for _, group in ipairs({c.ui, c.credits}) do
      if group then
        for _, object in ipairs(group.objects.by_class[Button] or {}) do
          if not object.dead then
            local text = plain(object.button_text)
            if not text:find('window size', 1, true) and not text:find('fullscreen', 1, true) and
              not text:find('video settings', 1, true) and not text:find('mouse control', 1, true) and
              not text:find('volume', 1, true) then choices[#choices+1] = object end
          end
        end
      end
    end
    local page = math.min(U.optionPage or 0, math.max(0, math.ceil(#choices/8)-1)); U.optionPage = page
    for index = page*8+1, math.min(#choices, page*8+8) do
      local i, object = index-page*8, choices[index]
      buttonTarget('option' .. index, wrap(object.button_text, 138, U.font),
        6+((i-1)%2)*157, 44+math.floor((i-1)/2)*40, 151, 39, object)
    end
    if #choices > 8 then
      add('options-prev', '< Previous', 6, 211, 151, 28, function() U.optionPage = math.max(0, page-1); U.elapsed = 1 end)
      add('options-next', 'Next >', 163, 211, 151, 28, function() U.optionPage = math.min(math.ceil(#choices/8)-1, page+1); U.elapsed = 1 end)
    end
  elseif c.name == 'mainmenu' then
    add('run', plain(c.arena_run_button.button_text or 'Start / continue run'), 16, 42, 288, 52,
      function() c.arena_run_button:action() end, yellow)
    add('options', 'Options', 16, 110, 288, 42, function() open_options(c) end)
  elseif c.name == 'buy_screen' then
    for i, name in ipairs({'shop', 'team', 'items'}) do
      add('tab-' .. name, name, 6+(i-1)*105, 28, 98, 27, function() U.tab = name; U.elapsed = 1 end,
        U.tab == name and yellow or white)
    end
    if U.tab == 'shop' then
      for i = 1, 3 do
        local card = c.cards[i]
        if card and not card.dead then
          buttonTarget('card' .. i, wrap(character_names[card.unit] or card.unit, 86, U.font) .. '\n\n' ..
            character_tiers[card.unit] .. ' gold', 6+(i-1)*105, 62, 98, 88, card, nil, character_colors[card.unit])
        end
      end
      buttonTarget('reroll', 'Reroll 2g', 6, 157, 99, 32, find(c, RerollButton))
      buttonTarget('lock', c.locked and 'Unlock' or 'Lock', 111, 157, 99, 32, find(c, LockButton))
      buttonTarget('level', 'Shop Lv.' .. c.shop_level, 216, 157, 98, 32, find(c, LevelButton))
    elseif U.tab == 'team' then
      for i, unit in ipairs(c.units) do
        local row, column = (i-1)%6, math.floor((i-1)/6)
        add('unit' .. i, i .. ' ' .. unit.character .. ' L' .. unit.level, 6+column*157, 62+row*21, 151, 20,
          function() U.selectedUnit = i; U.preview = {character = unit.character, level = unit.level}; U.elapsed = 1 end,
          character_colors[unit.character])
      end
      local i = U.selectedUnit
      if i and c.units[i] then
        local function move(delta)
          local j = math.max(1, math.min(#c.units, i+delta))
          c.units[i], c.units[j] = c.units[j], c.units[i]
          U.selectedUnit = j; c:set_party_and_sets()
          system.save_run(c.level, c.loop, gold, c.units, c.passives, c.shop_level, c.shop_xp, run_passive_pool, locked_state)
        end
        add('up', 'Up', 6, 190, 70, 22, function() move(-1) end)
        add('down', 'Down', 81, 190, 70, 22, function() move(1) end)
        local part = c.characters[i]
        buttonTarget('sell', 'Sell ' .. part:get_sale_price() .. 'g', 158, 190, 84, 22, part, 'm2')
        local reserve = part.parts and part.parts[1]
        if reserve then buttonTarget('sell-reserve', 'Rsv ' .. reserve:get_sale_price() .. 'g', 246, 190, 68, 22, reserve, 'm2') end
      end
    else
      local items, page = c.items or {}, U.itemPage or 0
      page = math.min(page, math.max(0, math.ceil(#items/6)-1)); U.itemPage = page
      for index = page*6+1, math.min(#items, page*6+6) do
        local i, item = index-page*6, items[index]
        buttonTarget('item' .. i, wrap(passive_names[item.passive] or item.passive, 140, U.font) ..
          ' L' .. item.level .. ' (' .. item.xp .. '/' .. item.max_xp .. ')',
          6+((i-1)%2)*157, 62+math.floor((i-1)/2)*42, 151, 40, item)
      end
      if #items > 6 then
        add('items-prev', '<', 6, 192, 70, 20, function() U.itemPage = math.max(0, page-1); U.elapsed = 1 end)
        add('items-next', '>', 81, 192, 70, 20, function() U.itemPage = math.min(math.ceil(#items/6)-1, page+1); U.elapsed = 1 end)
      end
      if U.preview and U.preview.passive then
        for _, item in ipairs(c.items or {}) do
          if item.passive == U.preview.passive then
            buttonTarget('sell-item', 'Sell item', 158, 192, 156, 20, item, 'm2')
          end
        end
      end
    end
    buttonTarget('go', 'GO!', 216, 215, 98, 24, find(c, GoButton), nil, yellow)
    add('options', 'Options', 6, 215, 135, 24, function() open_options(c) end)
    if U.preview then add('info-page', 'Info >', 149, 215, 59, 24, function() U.detailPage = (U.detailPage or 0)+1 end) end
  elseif c.name == 'arena' then
    if c.choosing_passives then
      for i, card in ipairs(c.cards or {}) do
        buttonTarget('passive' .. i, wrap(passive_names[card.passive] or card.passive, 140, U.font),
          6+((i-1)%2)*157, 50+math.floor((i-1)/2)*65, 151, 58, card)
      end
      buttonTarget('reroll', 'Reroll', 6, 191, 151, 34, find(c, RerollButton))
    elseif c.died then
      buttonTarget('restart', 'Restart run', 16, 176, 288, 42, c.restart_button, nil, yellow)
    else
      add('pause', 'Pause', 216, 209, 98, 29, function() open_options(c) end)
      add('classes', U.showClasses and 'Team' or 'Classes', 111, 209, 98, 29, function() U.showClasses = not U.showClasses; U.elapsed = 1 end)
      if U.preview then add('info-page', 'Info >', 6, 209, 98, 29, function() U.detailPage = (U.detailPage or 0)+1 end) end
      if U.showClasses then
        local counts, levels = get_number_of_units_per_class(c.units), get_class_levels(c.units)
        local names = {}
        for name, count in pairs(counts) do if count > 0 then names[#names+1] = name end end
        table.sort(names)
        for i, name in ipairs(names) do
          add('class-' .. name, name .. ' ' .. counts[name] .. ' / L' .. levels[name],
            6+math.floor((i-1)/8)*157, 52+((i-1)%8)*19, 151, 18,
            function() U.preview = {class = name, level = levels[name]} end, class_colors[name])
        end
      end
    end
  end
  U.focus = math.max(1, math.min(U.focus, #U.buttons))
end
function U.tick(dt)
  U.elapsed = U.elapsed + dt
  local c = main.current
  local signature = table.concat({c.name, tostring(c.paused), tostring(c.choosing_passives), tostring(c.died), tostring(c.won)}, ':')
  if U.state ~= c or U.group ~= c.main or U.signature ~= signature then
    U.state, U.group, U.signature = c, c.main, signature
    U.pending, U.pressed, U.selectedUnit, U.preview, U.optionPage = nil, nil, nil, nil, 0
    U.focus, U.elapsed = 1, 1
    U.cache = {} -- Release state-specific batches to GC instead of retaining runs.
  end
  if U.elapsed >= .1 then layout(c); U.elapsed = 0 end
  local held = U.pressed
  if held and held.button.target and held.button.target.hold_button and not held.triggered and
    held.inside ~= false and love.timer.getTime() - held.started >= held.button.target.hold_button then
    held.directHold, held.triggered = true, true; U.pending = held
  end
end
local function hit(x, y)
  for _, b in ipairs(U.buttons) do
    if x >= b.x and x < b.x+b.w and y >= b.y and y < b.y+b.h then return b end
  end
end
function U.press(id, x, y)
  if U.fallback then return false end
  if U.pressed then return true end
  local b = hit(x, y)
  if b then
    U.pressed = {id = id, button = b, state = U.state, group = U.group, started = love.timer.getTime()}
    if b.target and b.target.unit then U.preview = {character = b.target.unit, level = 1} end
    if b.target and b.target.passive then U.preview = {passive = b.target.passive, level = b.target.level or 1} end
    for i, candidate in ipairs(U.buttons) do if candidate == b then U.focus = i end end
  end
  return true
end
function U.release(id, x, y)
  if U.fallback then return false end
  local p = U.pressed
  if p and p.id ~= id then return true end
  U.pressed = nil
  local b = hit(x, y)
  if p and p.id == id and b and b.id == p.button.id and b.target == p.button.target and p.state == main.current and p.group == main.current.main then
    if not (b.target and b.target.hold_button) then U.pending = p end
  end
  return true
end
function U.move(id, x, y)
  local p = U.pressed
  if p and p.id == id then
    local b = hit(x, y)
    p.inside = b and b.id == p.button.id and b.target == p.button.target
    if not p.inside then p.started = love.timer.getTime() end
  end
end
function U.confirm()
  if U.fallback then return false end
  local b = U.buttons[U.focus]
  if b and b.target and b.target.hold_button then
    if not U.pressed then U.pressed = {id = 'confirm', button = b, state = U.state, group = U.group, started = love.timer.getTime()} end
  elseif b then U.pending = {button = b, state = U.state, group = U.group} end
  return true
end
-- Called before input:update, exactly once per fixed step. A queued click is
-- followed by a release on the next step, even if touch ended between frames.
function U.beforeStep()
  U.originalTarget = nil
  if U.escapePulse then input.keyboard_state.escape = false; U.escapePulse = nil end
  if U.backPending then
    local p = U.backPending; U.backPending = nil
    if p.state == main.current and p.group == main.current.main then input.keyboard_state.escape = true; U.escapePulse = true end
  end
  local released = U.pulse ~= nil
  if U.pulse then input.mouse_state[U.pulse] = false; U.pulse = nil end
  local p = U.pending; U.pending = nil
  if released and p then U.pending = p; return -1000, -1000 end
  if not p or p.state ~= main.current or p.group ~= main.current.main then
    if released then return -1000, -1000 end
    return
  end
  local b = p.button
  if p.directHold then if not b.target.dead then b.target:action(); U.elapsed = 1 end; return end
  if b.target then
    if b.target.dead then return end
    U.pulse = b.mouseButton or 'm1'
    U.originalTarget = b.target
    input.mouse_state[U.pulse] = true
    U.elapsed = 1
    return b.target.x*sx, b.target.y*sy
  elseif b.action then b.action(); U.elapsed = 1 end
end
function U.afterCamera()
  local target = U.originalTarget
  local groupCamera = target and target.group and target.group.camera
  if groupCamera then groupCamera.mouse.x, groupCamera.mouse.y = target.x, target.y end
end
local function drawButtons()
  for i, b in ipairs(U.buttons) do
    color({r = .16, g = .16, b = .19})
    love.graphics.rectangle('fill', b.x, b.y, b.w, b.h)
    color(i == U.focus and yellow or b.color)
    love.graphics.rectangle('line', b.x, b.y, b.w, b.h)
    label('button-' .. b.id, b.text, b.x+5, b.y+3, b.color, false, b.w-10)
  end
end
local function team(c, top)
  local units = c.units or {}
  local liveByCharacter = {}
  if not top and c.player then
    for _, unit in ipairs(c.player:get_all_units()) do liveByCharacter[unit.character] = unit end
  end
  for i, unit in ipairs(units) do
    local x, y = top and (10+math.floor((i-1)/6)*190) or (8+math.floor((i-1)/6)*156),
      (top and 38 or 52)+((i-1)%6)*(top and 27 or 25)
    local text = i .. '. ' .. unit.character .. ' Lv.' .. unit.level
    label('team-' .. i, text, x+13, y, character_colors[unit.character], false, top and 170 or 136)
    color(character_colors[unit.character]); love.graphics.rectangle('fill', x, y+4, 8, 8)
    if top then
      local reserve = unit.reserve or {}
      label('reserve-' .. i, 'reserve ' .. (reserve[1] or 0) .. '/' .. (reserve[2] or 0), x+13, y+14, white)
    elseif c.player then
      local u = liveByCharacter[unit.character]
      color({r = .23, g = .23, b = .26}); love.graphics.rectangle('fill', x+13, y+18, 120, 3)
      if u then color(character_colors[unit.character]); love.graphics.rectangle('fill', x+13, y+18, 120*math.max(0, math.min(1, u.hp/u.max_hp)), 3) end
      if u and u.character_hp then
        color(yellow); love.graphics.rectangle('fill', x+13, y+22, 120*u.character_hp.cooldown_ratio, 2)
      end
    end
  end
end
local function details(c)
  local p = U.preview
  if not p then return end
  if U.descriptionPreview ~= p or U.descriptionNG ~= current_new_game_plus then
    local savedRandom = random.generator:getState()
    local ok, text = pcall(function()
      local text
    if p.character then text = character_class_strings[p.character] .. '\n' .. character_descriptions[p.character](p.level) ..
      '\nLv.3: ' .. character_effect_descriptions[p.character]()
    elseif p.passive then text = passive_descriptions_level[p.passive](p.level)
    else text = class_descriptions[p.class](p.level) end
      return text
    end)
    random.generator:setState(savedRandom) -- UI previews must not consume the run's random sequence.
    if not ok then error(text) end
    U.description = wrap(text, 380, U.font)
    U.descriptionLines, U.detailPage = {}, 0
    for line in U.description:gmatch('[^\n]+') do U.descriptionLines[#U.descriptionLines+1] = line end
    U.descriptionPreview, U.descriptionNG = p, current_new_game_plus
  end
  -- Details use the full width below the compact team summary on demand.
  color({r = .10, g = .10, b = .12}); love.graphics.rectangle('fill', 0, 104, 400, 136)
  local pages = math.max(1, math.ceil(#U.descriptionLines/5))
  U.detailPage = (U.detailPage or 0)%pages
  if U.pagePreview ~= p or U.pageIndex ~= U.detailPage then
    local shown = {}
    for i = U.detailPage*5+1, math.min(#U.descriptionLines, U.detailPage*5+5) do shown[#shown+1] = U.descriptionLines[i] end
    U.pageText, U.pagePreview, U.pageIndex = table.concat(shown, '\n'), p, U.detailPage
  end
  label('detail-title', (p.character or (p.passive and passive_names[p.passive]) or p.class) ..
    (pages > 1 and ' ' .. (U.detailPage+1) .. '/' .. pages or ''), 10, 110, yellow, true)
  label('detail-body', U.pageText, 10, 137)
end
function U.draw(screen)
  local c = main.current
  love.graphics.setColor(1, 1, 1)
  if screen == 'bottom' then
    if U.fallback then
      love.graphics.push(); love.graphics.translate(0, 30); love.graphics.scale(2/3)
      if c.name == 'buy_screen' then c:draw()
      else c.ui:draw(); if c.credits then c.credits:draw() end end
      love.graphics.pop()
      label('fallback', 'Options / touch', 8, 4, yellow)
      return
    end
    if U.modal then
      label('options-heading', c.won and 'RUN COMPLETE' or c.in_credits and 'CREDITS' or 'OPTIONS', 8, 4, yellow, true)
      label('options-help', 'Touch an option. B: resume.', 8, 25)
    elseif c.name == 'buy_screen' then
      label('shop-heading', 'SHOP  ' .. gold .. 'g  /  Lv.' .. c.level, 8, 3, yellow, true)
    elseif c.name == 'mainmenu' then
      label('menu-heading', 'SNKRX', 16, 8, yellow, true)
      label('help', 'Touch to choose. A to confirm.\nD-pad LEFT / RIGHT: turn\nSELECT: exit', 16, 170)
    else
      label('arena-heading', (c.died and 'RUN ENDED' or c.choosing_passives and 'CHOOSE AN ITEM' or 'LEVEL ' .. c.level), 8, 4, yellow, true)
      if not c.choosing_passives then
        local progress = c.start_time and c.start_time > 0 and 'Starts in ' .. c.start_time or
          c.boss_level and 'Defeat the elite' or 'Wave ' .. math.min(c.wave or 0, c.max_waves or 0) .. '/' .. (c.max_waves or 0)
        label('wave', progress .. '   Gold ' .. gold, 8, 29)
        if not U.showClasses then team(c, false) end
        if not U.preview then label('fps', love.timer.getFPS() .. ' FPS', 8, 213) end
      end
    end
    drawButtons()
    if c.name == 'buy_screen' and c.ui then
      for _, info in ipairs(c.ui.objects.by_class[InfoText] or {}) do
        if not info.dead and info.text and info.sx > .1 then
          local line = info.text.lines[1]
          if line then
            color({r = .08, g = .08, b = .1}); love.graphics.rectangle('fill', 4, 191, 308, 22)
            label('message', plain(line.raw_text):sub(1, 42), 8, 193, yellow)
            break
          end
        end
      end
    end
  elseif U.modal then
    love.graphics.push(); love.graphics.translate(0, 7); love.graphics.scale(5/6); draw(); love.graphics.pop()
  elseif c.name == 'buy_screen' then
    label('party-title', 'TEAM ' .. #c.units .. '/' .. max_units, 10, 6, yellow, true)
    team(c, true); details(c)
    if not U.preview then label('shop-tip', 'Touch a hero to hire. Three copies level up.', 10, 220) end
  elseif c.name == 'arena' then
    local scale = math.min(392/c.w, 232/c.h)
    love.graphics.push(); love.graphics.translate(200, 120); love.graphics.scale(scale)
    love.graphics.translate(-gw/2, -gh/2)
    c.floor:draw(); c.main:draw(); c.post_main:draw(); c.effects:draw()
    love.graphics.pop()
    if c.choosing_passives or U.showClasses then details(c) end
  else
    love.graphics.push(); love.graphics.translate(0, 7); love.graphics.scale(5/6); draw(); love.graphics.pop()
  end
end
return U
