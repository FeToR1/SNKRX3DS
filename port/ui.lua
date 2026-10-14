-- Console presentation only. All purchases/upgrades/sales use upstream handlers.
local U = {buttons = {}, cache = {}, tab = 'shop', elapsed = 1, focus = 1}
local design = require('design')
local white = {r = 218/255, g = 218/255, b = 218/255, a = 1}
local yellow = {r = 250/255, g = 207/255, b = 0, a = 1}
local function palette(name, index, fallback) return _G[name] and _G[name][index] or fallback or white end
local function plain(text) return tostring(text or ''):gsub('%b[]', '') end
local function color(c) c = c or white; love.graphics.setColor(c.r, c.g, c.b, c.a or 1) end
local function rounded(mode, x, y, w, h, c, radius)
  color(c)
  love.graphics.rectangle(mode, x, y, w, h, radius or design.radius, radius or design.radius)
end
local function icon(name, x, y, size, c)
  local asset = _G[name]
  if asset and asset.draw and asset.w and asset.h then
    local scale = size/math.max(asset.w, asset.h)
    asset:draw(x, y, 0, scale, scale, 0, 0, c or white)
  end
end
local function label(slot, text, x, y, c, large, width)
  text = plain(text)
  c = c or white
  local font = large == 'small' and U.small or large and U.heading or U.font
  local old = U.cache[slot]
  if not old or old.source ~= text or old.basefont ~= font or old.width ~= width or
      old.r ~= c.r or old.g ~= c.g or old.b ~= c.b or old.a ~= (c.a or 1) then
    old = {source = text, basefont = font, width = width, r = c.r, g = c.g, b = c.b, a = c.a or 1}
    if width and font:getWidth(text) > width then
      font = U.small
      while #text > 1 and font:getWidth(text) > width do text = text:sub(1, -2) end
    end
    old.text, old.font = text, font
    -- CTR retained text stores vertex colors; capture the intended tint in the
    -- batch instead of relying on the current graphics color at draw time.
    old.batch = love.graphics.newTextBatch and love.graphics.newTextBatch(font, {{c.r, c.g, c.b, c.a or 1}, text})
    U.cache[slot] = old
  end
  if old.batch then
    love.graphics.setColor(1, 1, 1); love.graphics.draw(old.batch, x, y); color(c)
  else color(c); love.graphics.setFont(old.font); love.graphics.print(old.text, x, y) end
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
  if object then
    local b = add(id, text, x, y, w, h, nil, c, object, mouseButton)
    if not mouseButton then
      if object.unit then b.preview = {character = object.unit, level = 1}; b.kind = 'hero'
      elseif object.passive then b.preview = {passive = object.passive, level = object.level or 1}; b.kind = 'item' end
    end
    return b
  end
end
function U.load()
  U.font = love.graphics.newFont('assets/fonts/PixulBrush.ttf', 16)
  U.heading = love.graphics.newFont('assets/fonts/FatPixelFont.ttf', 24)
  U.small = love.graphics.newFont('assets/fonts/PixulBrush.ttf', 12)
  U.victory = love.graphics.newFont('assets/fonts/FatPixelFont.ttf', 32)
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
              not text:find('video settings', 1, true) and not text:find('mouse control', 1, true) then choices[#choices+1] = object end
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
      add('options-prev', 'Previous', 6, 211, 151, 28, function() U.optionPage = math.max(0, page-1); U.elapsed = 1 end)
      add('options-next', 'Next', 163, 211, 151, 28, function() U.optionPage = math.min(math.ceil(#choices/8)-1, page+1); U.elapsed = 1 end)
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
          buttonTarget('card' .. i, character_names[card.unit] or card.unit,
            design.shop.heroX+(i-1)*design.shop.heroStep, design.shop.heroY,
            design.shop.heroW, design.shop.heroH, card, nil, character_colors[card.unit])
        end
      end
      buttonTarget('reroll', 'Reroll 2g', 6, 157, 99, 32, find(c, RerollButton))
      buttonTarget('lock', c.locked and 'Unlock' or 'Lock', 111, 157, 99, 32, find(c, LockButton))
      buttonTarget('level', 'Shop Lv.' .. c.shop_level, 216, 157, 98, 32, find(c, LevelButton))
      local items, page = c.items or {}, U.shopItemPage or 0
      page = math.min(page, math.max(0, math.ceil(#items/10)-1)); U.shopItemPage = page
      for index = page*10+1, math.min(#items, page*10+10) do
        local item = items[index]
        local b = add('shop-artifact' .. index, '', design.shop.itemX+(index-page*10-1)*design.shop.itemStep,
          design.shop.itemY, design.shop.itemW, design.shop.itemH)
        b.kind, b.preview = 'artifact', {passive = item.passive, level = item.level}
      end
      if #items > 10 then
        add('shop-items-next', '+', 290, 191, 24, 21, function() U.shopItemPage = (page+1)%math.ceil(#items/10); U.elapsed = 1 end)
      end
    elseif U.tab == 'team' then
      for i, unit in ipairs(c.units) do
        local row, column = (i-1)%6, math.floor((i-1)/6)
        local b = add('unit' .. i, i .. ' ' .. unit.character .. ' L' .. unit.level, 6+column*157, 62+row*21, 151, 20,
          function() U.selectedUnit = i; U.preview = {character = unit.character, level = unit.level}; U.elapsed = 1 end,
          character_colors[unit.character])
        b.preview = {character = unit.character, level = unit.level}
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
        buttonTarget('item' .. i, passive_names[item.passive] or item.passive,
          6+((i-1)%2)*157, 62+math.floor((i-1)/2)*42, 151, 40, item)
      end
      if #items > 6 then
        add('items-prev', 'Prev', 6, 192, 70, 20, function() U.itemPage = math.max(0, page-1); U.elapsed = 1 end)
        add('items-next', 'Next', 81, 192, 70, 20, function() U.itemPage = math.min(math.ceil(#items/6)-1, page+1); U.elapsed = 1 end)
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
    if U.preview then add('info-page', 'More', 149, 215, 59, 24, function() U.detailPage = (U.detailPage or 0)+1 end) end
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
      add('classes', U.showClasses and 'Team' or 'Classes', 240, 27, 74, 23, function() U.showClasses = not U.showClasses; U.elapsed = 1 end)
      add('turn-left', 'LEFT', 6, design.battle.controlY, 99, design.battle.controlH).control = 'm1'
      add('turn-right', 'RIGHT', 111, design.battle.controlY, 99, design.battle.controlH).control = 'm2'
      if U.showClasses then
        local counts, levels = get_number_of_units_per_class(c.units), get_class_levels(c.units)
        local names = {}
        for name, count in pairs(counts) do if count > 0 then names[#names+1] = name end end
        table.sort(names)
        for i, name in ipairs(names) do
          local b = add('class-' .. name, name .. ' ' .. counts[name] .. ' / L' .. levels[name],
            6+math.floor((i-1)/8)*157, 52+((i-1)%8)*15, 151, 15,
            function() U.preview = {class = name, level = levels[name]} end, class_colors[name])
          b.preview = {class = name, level = levels[name]}
        end
      else
        for i, unit in ipairs(c.units or {}) do
          local b = add('battle-unit' .. i, '', 6+math.floor((i-1)/6)*156,
            52+((i-1)%6)*design.battle.teamRow, 151, design.battle.teamRow)
          b.kind, b.preview = 'inspect', {character = unit.character, level = unit.level}
        end
      end
      local passives, page = c.passives or {}, U.battleItemPage or 0
      page = math.min(page, math.max(0, math.ceil(#passives/10)-1)); U.battleItemPage = page
      for index = page*10+1, math.min(#passives, page*10+10) do
        local passive = passives[index]
        local b = add('battle-item' .. index, '', design.battle.itemX+(index-page*10-1)*design.battle.itemStep,
          design.battle.itemY, design.battle.itemW, design.battle.itemH)
        b.kind, b.preview = 'artifact', {passive = passive.passive, level = passive.level}
      end
      if #passives > 10 then
        add('battle-items-next', '+', 290, 179, 24, 25, function() U.battleItemPage = (page+1)%math.ceil(#passives/10); U.elapsed = 1 end)
      end
    end
  end
  if U.preview and c.name == 'arena' and not U.modal then
    add('info-page', 'More', 150, 4, 60, 23, function() U.detailPage = (U.detailPage or 0)+1 end)
    add('info-close', 'Close', 216, 4, 98, 23, function() U.preview = nil; U.elapsed = 1 end)
  elseif U.preview and c.name == 'buy_screen' then
    add('info-close', 'x', 286, 3, 28, 23, function() U.preview = nil; U.elapsed = 1 end)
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
  if held and not held.triggered and held.inside ~= false then
    local b, duration = held.button, love.timer.getTime() - held.started
    if b.preview and duration >= .45 then
      U.preview, U.detailPage, U.elapsed = b.preview, 0, 1
      held.inspected, held.triggered = true, true
    elseif b.target and b.target.hold_button and duration >= b.target.hold_button then
      held.directHold, held.triggered = true, true; U.pending = held
    end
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
    if not p.inspected and not b.control and not (b.target and b.target.hold_button) then U.pending = p end
  end
  return true
end
function U.move(id, x, y)
  local p = U.pressed
  if p and p.id == id then
    local b = hit(x, y)
    if p.button.control and b and b.control then p.button = b end
    p.inside = b ~= nil and b.id == p.button.id and b.target == p.button.target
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
  if U.steerPulse then input.mouse_state[U.steerPulse] = false; U.steerPulse = nil end
  local held = U.pressed
  if held and held.button.control and held.inside ~= false and held.state == main.current and
      not modal(main.current) and not main.current.died and not main.current.choosing_passives then
    U.steerPulse = held.button.control; input.mouse_state[U.steerPulse] = true
  end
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
  if b.control then return end
  if b.preview and b.kind == 'item' then U.preview = b.preview end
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
    local held = U.pressed and U.pressed.button.id == b.id and U.pressed.inside ~= false
    local selected = held or i == U.focus
    local tint = b.color or palette('fg', 0)
    if b.kind ~= 'inspect' then
      local flat = b.kind == 'hero' or b.kind == 'item' or b.kind == 'artifact'
      local fill = palette('bg', selected and 2 or 1)
      if b.id == 'go' or b.id == 'run' or b.id == 'restart' then fill = palette('green', 0); tint = palette('bg', 0) end
      if not flat then rounded('fill', b.x, b.y, b.w, b.h-2, fill) end
      if selected then rounded('line', b.x, b.y, b.w, b.h-2, yellow) end
    end
    if b.kind == 'hero' then
      local hero, target = b.preview.character, b.target
      rounded('fill', b.x+b.w/2-11, b.y+9, 22, 22, character_colors[hero], 4)
      label('hero-tier-' .. b.id, tostring(character_tiers[hero]), b.x+b.w/2-4, b.y+12, palette('bg', 0))
      label('hero-name-' .. b.id, b.text, b.x+5, b.y+35, tint, false, b.w-10)
      local classes = character_classes[hero]
      for j, class in ipairs(classes) do
        local x = b.x+b.w/2+(j-(#classes+1)/2)*23
        rounded('fill', x-9, b.y+51, 18, 22, class_colors[class], 4)
        icon(class, x, b.y+62, 14, palette('bg', 0))
      end
      label('hero-price-' .. b.id, (target.cost or character_tiers[hero]) .. 'g', b.x+7, b.y+72, yellow)
      for j = 1, math.min(target.owned_n or 0, 9) do
        rounded('fill', b.x+40+(j-1)%3*6, b.y+74+math.floor((j-1)/3)*4, 3, 3, character_colors[hero], 1)
      end
    elseif b.kind == 'artifact' then
      icon(b.preview.passive, b.x+b.w/2, b.y+b.h/2-1, 20)
    elseif b.kind == 'item' then
      local size = math.min(30, b.h-12)
      icon(b.preview.passive, b.x+22, b.y+b.h/2-2, size)
      label('item-name-' .. b.id, b.text, b.x+42, b.y+5, tint, false, b.w-47)
      if b.target.level then
        label('item-level-' .. b.id, 'Lv.' .. b.target.level .. (b.target.unlevellable and '' or '  ' .. (b.target.xp or 0) .. '/' .. (b.target.max_xp or 0)),
          b.x+42, b.y+23, yellow, false, b.w-47)
      end
    elseif b.kind ~= 'inspect' then
      label('button-' .. b.id, b.text, b.x+5, b.y+math.max(3, (b.h-U.font:getHeight())/2-1), tint, false, b.w-10)
    end
    if held and b.preview and not U.pressed.inspected then
      local ratio = math.min(1, (love.timer.getTime()-U.pressed.started)/.45)
      rounded('fill', b.x+3, b.y+b.h-3, (b.w-6)*ratio, 2, yellow, 1)
    end
  end
end
local function team(c, top)
  local units = c.units or {}
  local liveByCharacter = {}
  if not top and c.player then
    for _, unit in ipairs(c.player:get_all_units()) do liveByCharacter[unit.character] = unit end
  end
  for i, unit in ipairs(units) do
    local x, y = top and (design.party.x+math.floor((i-1)/6)*design.party.columnStep) or (8+math.floor((i-1)/6)*156),
      (top and design.party.y or 52)+((i-1)%6)*(top and design.party.rowStep or design.battle.teamRow)
    local text = i .. '. ' .. unit.character .. ' Lv.' .. unit.level
    label('team-' .. i, text, x+13, y, character_colors[unit.character], false, top and design.party.nameWidth or 136)
    rounded('fill', x, y+4, 8, 8, character_colors[unit.character], 2)
    if top then
      local reserve = unit.reserve or {}
      label('reserve-' .. i, 'reserve ' .. (reserve[1] or 0) .. '/' .. (reserve[2] or 0), x+13, y+14, palette('fg', -9), 'small')
    elseif c.player then
      local u = liveByCharacter[unit.character]
      color({r = .23, g = .23, b = .26}); love.graphics.rectangle('fill', x+13, y+15, 120, 3)
      if u then color(character_colors[unit.character]); love.graphics.rectangle('fill', x+13, y+15, 120*math.max(0, math.min(1, u.hp/u.max_hp)), 3) end
      if u and u.character_hp then
        color(yellow); love.graphics.rectangle('fill', x+13, y+19, 120*(u.character_hp.cooldown_ratio or 0), 1)
      end
    end
  end
end
local function shopClasses(c)
  label('shop-classes-heading', 'CLASSES', design.classes.x, 10, white, true, 164)
  local counts, levels = get_number_of_units_per_class(c.units), get_class_levels(c.units)
  local names = {}
  for name, count in pairs(counts) do if count > 0 then names[#names+1] = name end end
  table.sort(names)
  local columnStep = math.min(design.classes.columnStep, math.floor(164/math.max(1, math.ceil(#names/8))))
  for i, name in ipairs(names) do
    local x = design.classes.x+math.floor((i-1)/8)*columnStep
    local y = design.classes.y+((i-1)%8)*design.classes.rowStep
    local active = levels[name] > 0
    icon(name, x+8, y+10, 16, active and class_colors[name] or palette('fg', -9))
    label('shop-class-name-' .. name, name, x+21, y, class_colors[name], 'small', columnStep-22)
    label('shop-class-count-' .. name, counts[name] .. ' / L' .. levels[name], x+21, y+12,
      active and class_colors[name] or palette('fg', -9), 'small')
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
    U.description = wrap(text, 372, U.font)
    U.descriptionLines, U.detailPage = {}, 0
    for line in U.description:gmatch('[^\n]+') do U.descriptionLines[#U.descriptionLines+1] = line end
    U.descriptionPreview, U.descriptionNG = p, current_new_game_plus
  end
  rounded('fill', 4, 4, 392, 232, palette('bg', 0), 7)
  rounded('line', 4, 4, 392, 232, palette('bg', 3), 7)
  local pages = math.max(1, math.ceil(#U.descriptionLines/9))
  U.detailPage = (U.detailPage or 0)%pages
  if U.pagePreview ~= p or U.pageIndex ~= U.detailPage then
    local shown = {}
    for i = U.detailPage*9+1, math.min(#U.descriptionLines, U.detailPage*9+9) do shown[#shown+1] = U.descriptionLines[i] end
    U.pageText, U.pagePreview, U.pageIndex = table.concat(shown, '\n'), p, U.detailPage
  end
  if p.passive or p.class then icon(p.passive or p.class, 25, 26, 24, p.class and class_colors[p.class])
  else rounded('fill', 13, 14, 22, 22, character_colors[p.character], 4) end
  label('detail-title', (p.character or (p.passive and passive_names[p.passive]) or p.class) ..
    (pages > 1 and ' ' .. (U.detailPage+1) .. '/' .. pages or ''), 46, 15, yellow, true, 335)
  label('detail-body', U.pageText, 14, 48)
  label('detail-help', 'Hold to inspect / More to turn the page', 14, 215, palette('fg', -9))
end
local function banner(text, tint)
  rounded('fill', 35, 20, 330, 53, palette('bg', 0), 8)
  love.graphics.setFont(U.victory); color(tint or yellow)
  love.graphics.print(text, math.max(8, 200-U.victory:getWidth(text)/2), 30)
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
      if U.tab == 'shop' then label('shop-items-title', 'items', 8, 192, white, 'small') end
    elseif c.name == 'mainmenu' then
      label('menu-heading', 'SNKRX', 16, 8, yellow, true)
      label('help', 'Touch to choose. A to confirm.\nD-pad LEFT / RIGHT: turn\nSELECT: exit', 16, 170)
    else
      label('arena-heading', (c.died and 'RUN ENDED' or c.choosing_passives and 'CHOOSE AN ITEM' or 'LEVEL ' .. c.level), 8, 4, yellow, true)
      if not c.choosing_passives then
        local progress = c.start_time and c.start_time > 0 and 'Starts in ' .. c.start_time or
          c.boss_level and 'Defeat the elite' or 'Wave ' .. math.min(c.wave or 0, c.max_waves or 0) .. '/' .. (c.max_waves or 0)
        label('wave', progress .. '   Gold ' .. gold, 8, 29, white, false, 225)
        if not U.showClasses then team(c, false) end
        label('artifacts-title', 'ARTIFACTS', 8, 168, palette('fg', -9), 'small')
      end
    end
    drawButtons()
    if c.name == 'buy_screen' and c.ui then
      for _, info in ipairs(c.ui.objects.by_class[InfoText] or {}) do
        if not info.dead and info.text and info.sx > .1 then
          local line = info.text.lines[1]
          if line then
            local message = plain(line.raw_text)
            -- Desktop hover tooltips are replaced by explicit inspection.
            -- Only purchase errors become touch-screen notices; artifact slots
            -- must remain visible when an upstream class tooltip is alive.
            if message:find('not enough', 1, true) or message:find('max level', 1, true) or
                message:find('maximum number', 1, true) or message:find('no units', 1, true) then
              rounded('fill', 4, 55, 308, 23, palette('bg', -2))
              label('message', message, 8, 59, yellow, false, 300)
              break
            end
          end
        end
      end
    end
  elseif U.modal and c.name ~= 'arena' then
    love.graphics.push(); love.graphics.translate(0, 7); love.graphics.scale(5/6); draw(); love.graphics.pop()
  elseif c.name == 'buy_screen' then
    label('party-title', 'PARTY ' .. #c.units .. '/' .. max_units, 10, 6, yellow, true, 210)
    team(c, true); shopClasses(c); details(c)
    if not U.preview then label('shop-tip', 'Hold a hero / item to inspect.', 10, 220, white, false, 205) end
  elseif c.name == 'arena' then
    local scale = math.min(392/c.w, 232/c.h)
    love.graphics.push(); love.graphics.translate(200, 120); love.graphics.scale(scale)
    love.graphics.translate(-gw/2, -gh/2)
    c.floor:draw(); c.main:draw(); c.post_main:draw()
    c.effects:draw_all_except({CharacterHP})
    love.graphics.pop()
    if U.preview then details(c) end
    if c.won then banner('VICTORY!', palette('green', 0))
    elseif c.arena_clear_text and not c.arena_clear_text.dead then banner('ARENA CLEAR!', palette('green', 0))
    elseif c.died then banner('YOU DIED', palette('red', 0))
    elseif c.start_time and c.start_time > 0 and not U.preview then banner(tostring(c.start_time)) end
  else
    love.graphics.push(); love.graphics.translate(0, 7); love.graphics.scale(5/6); draw(); love.graphics.pop()
  end
end
return U
