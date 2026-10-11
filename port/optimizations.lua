-- Preserve gameplay; compile repeated input and text lookups once instead of
-- scanning desktop-sized lookup tables in the 3DS Lua interpreter every frame.
local O = {}
local enemyGrid = require('enemy_grid')

function O.installTypes()
  local original = Object.is
  local ancestors = setmetatable({}, {__mode = 'k'})
  local function is(self, target)
    local class = getmetatable(self)
    if not class then return false end
    if class == target then return true end
    local known = ancestors[class]
    if not known then
      known = {}
      local parent = class
      while parent do known[parent] = true; parent = getmetatable(parent) end
      ancestors[class] = known
    end
    return known[target] or false
  end
  Object.is = is
  for _, class in pairs(_G) do
    if type(class) == 'table' and rawget(class, 'is') == original then class.is = is end
  end
end

function O.snapshotCells(group)
  local snapshot = group._cellSnapshot
  if not snapshot then snapshot = {objects = {}, xs = {}, ys = {}, count = 0}; group._cellSnapshot = snapshot end
  local objects, xs, ys, count = snapshot.objects, snapshot.xs, snapshot.ys, 0
  for i = 1, #group.objects do
    local object = group.objects[i]
    count = i
    objects[i], xs[i], ys[i] = object, object.x, object.y
  end
  for i = count + 1, snapshot.count do objects[i], xs[i], ys[i] = nil, nil, nil end
  snapshot.count, snapshot.cellSize, snapshot.built = count, group.cell_size, false
  group.cells = {}
end

function O.ensureCells(group)
  local snapshot = group._cellSnapshot
  if not snapshot or snapshot.built then return end
  local cells, objects, xs, ys = group.cells, snapshot.objects, snapshot.xs, snapshot.ys
  local size = snapshot.cellSize
  for i = 1, snapshot.count do
    local cx, cy = math.floor(xs[i]/size), math.floor(ys[i]/size)
    if cx == cx and cy == cy then
      local column = cells[cx]
      if not column then column = {}; cells[cx] = column end
      local bucket = column[cy]
      if not bucket then bucket = {}; column[cy] = bucket end
      bucket[#bucket + 1] = objects[i]
    end
  end
  snapshot.built = true
end

function O.syncRectangle(self)
  local shape = self.shape
  if not Rectangle or getmetatable(shape) ~= Rectangle or
      shape.get_centroid ~= Polygon.get_centroid or shape.move_to ~= Polygon.move_to then return false end
  if self._pointsFixture ~= self.fixture then
    self._pointsFixture = self.fixture
    self._localBodyPoints = {self.fixture:getShape():getPoints()}
  end
  local points = self._localBodyPoints
  if #points ~= 8 then return false end
  if O.native then return O.native.rectangle(shape, self.body, points, self.x, self.y) end
  local x1, y1, x2, y2, x3, y3, x4, y4 = self.body:getWorldPoints(unpack(points))
  -- Same summation order as Polygon:get_centroid, then the same translation
  -- as Polygon:move_to. Preserve the upstream centroid before translation.
  shape.cx, shape.cy = (((0 + x1) + x2) + x3 + x4)/4, (((0 + y1) + y2) + y3 + y4)/4
  local dx, dy = 0, 0
  if shape.x and shape.y then dx, dy = self.x - shape.x, self.y - shape.y end
  local vertices = shape.vertices
  if #vertices ~= 8 then vertices = {}; shape.vertices = vertices end
  vertices[1], vertices[2], vertices[3], vertices[4] = x1 + dx, y1 + dy, x2 + dx, y2 + dy
  vertices[5], vertices[6], vertices[7], vertices[8] = x3 + dx, y3 + dy, x4 + dx, y4 + dy
  shape.x, shape.y = self.x, self.y
  return true
end

function O.installPreviews()
  -- Upstream tooltips allocate a temporary physics world. Its callbacks capture
  -- the group; explicit destruction releases their registry references.
  local function preview(character, level, read)
    local group = Group():set_as_physics_world(32, 0, 0, {'player','enemy','projectile','enemy_projectile'})
    local player
    local ok, result = pcall(function()
      player = Player{group = group, leader = true, character = character, level = level, follower_index = 1}
      player:update(0)
      return read(player)
    end)
    -- init_unit also registers hidden bars in the current screen's effects
    -- group. Retire those through its normal deletion path on the next update.
    if player then
      player.dead = true
      if player.hp_bar then player.hp_bar.dead = true end
      if player.effect_bar then player.effect_bar.dead = true end
    end
    group:destroy()
    if not ok then error(result, 0) end
    return result
  end
  get_character_stat = function(character, level, stat)
    return preview(character, level, function(player) return math.round(player[stat], 2) end)
  end
  get_character_stat_string = function(character, level)
    return preview(character, level, function(player)
      return '[red]HP: [red]' .. player.max_hp .. '[fg], [red]DMG: [red]' .. player.dmg .. '[fg], [green]ASPD: [green]' .. math.round(player.aspd_m, 2) ..
        'x[fg], [blue]AREA: [blue]' .. math.round(player.area_dmg_m*player.area_size_m, 2) .. 'x[fg], [yellow]DEF: [yellow]' ..
        math.round(player.def, 2) .. '[fg], [green]MVSPD: [green]' .. math.round(player.v, 2) .. '[fg]'
    end)
  end
end

function O.installBars()
  for _, class in ipairs({HPBar, EffectBar}) do
    local original = class.update
    function class:update(dt)
      if not self.dead and not self.body and not self.shape and
          next(self.t.triggers) == nil and next(self.flashes.trigger.triggers) == nil and
          #self.springs.names == 0 and #self.hfx.names == 0 and
          self.spring.v == 0 and self.spring.x == self.spring.target_x then
        -- Idle bars have no animation to advance, but retain both timer clocks
        -- and the original parent movement/death behavior.
        self.t.time = self.t.time + dt
        self.flashes.trigger.time = self.flashes.trigger.time + dt
        self:follow_parent_exclusively()
      else original(self, dt) end
    end
  end
end

-- Shape queries only need a collision predicate. Keep upstream's detailed
-- intersection path at the boundary; reject disjoint bounds and accept full
-- containment without its temporary intersection lists and segment tests.
function O.circleQuery(circle, polygon)
  local vertices, radius = polygon.vertices, circle.rs
  if not vertices or #vertices < 6 or radius < 0 then return end
  local minX, maxX, minY, maxY = math.huge, -math.huge, math.huge, -math.huge
  local contained = true
  for i = 1, #vertices, 2 do
    local x, y = vertices[i], vertices[i+1]
    if x < minX then minX = x end
    if x > maxX then maxX = x end
    if y < minY then minY = y end
    if y > maxY then maxY = y end
    if not (math.distance(circle.x, circle.y, x, y) <= radius) then contained = false end
  end
  if contained then return true end
  -- Leave tangencies and fuzzy boundary comparisons to the original library.
  local padding = 0.0001
  if circle.x + radius < minX - padding or circle.x - radius > maxX + padding or
      circle.y + radius < minY - padding or circle.y - radius > maxY + padding then return false end
end

function O.installGroups()
  local destroy = Group.destroy
  function Group:destroy()
    local result = destroy(self)
    self._cellSnapshot, self._enemyGrid = nil, nil
    return result
  end
  local add = Group.add
  function Group:add(object)
    local result = add(self, object)
    enemyGrid.add(self, object)
    return result
  end
  function Group:get_objects_by_classes(classes)
    local result = {}
    for _, class in ipairs(classes) do
      local objects = self.objects.by_class[class]
      if objects then
        for i = 1, #objects do result[#result + 1] = objects[i] end
      end
    end
    return result
  end
  local originalQuery = Group.get_objects_in_shape
  function Group:get_objects_in_shape(shape, objectTypes, excluded)
    O.ensureCells(self)
    if not objectTypes then return originalQuery(self, shape, objectTypes, excluded) end
    local result = {}
    local circle = Circle and getmetatable(shape) == Circle
    local cx1, cy1 = math.floor((shape.x-shape.w)/self.cell_size), math.floor((shape.y-shape.h)/self.cell_size)
    local cx2, cy2 = math.floor((shape.x+shape.w)/self.cell_size), math.floor((shape.y+shape.h)/self.cell_size)
    for cx = cx1, cx2 do
      local column = self.cells[cx]
      if column then
        for cy = cy1, cy2 do
          local objects = column[cy]
          if objects then
            for i = 1, #objects do
              local object, skip = objects[i], false
              if excluded then
                for j = 1, #excluded do
                  if excluded[j].id == object.id then skip = true; break end
                end
              end
              if not skip then
                for j = 1, #objectTypes do
                  if object:is(objectTypes[j]) then
                    local collision
                    if object.shape then
                      if circle and Polygon and object.shape.is_colliding_with_shape == Polygon.is_colliding_with_shape and
                          object.shape.is_colliding_with_circle == Polygon.is_colliding_with_circle then
                        collision = O.circleQuery(shape, object.shape)
                      end
                      if collision == nil then collision = object.shape:is_colliding_with_shape(shape) end
                    end
                    if collision then result[#result + 1] = object end
                    break
                  end
                end
              end
            end
          end
        end
      end
    end
    return result
  end
end

function O.installSteering()
  local truncate = Vector.truncate
  function Vector:truncate(max)
    -- A zero vector stays zero, including a zero speed/force limit.
    if self.x == 0 and self.y == 0 then return self end
    return truncate(self, max)
  end
  local oldWander = Physics.wander
  local oldSeparate = Physics.steering_separate
  local oldSteering = Physics.steering_update
  local oldForce = Physics.calculate_steering_force
  local function accumulate(self, rs, range, objects, fx, fy)
    local x, y, id = self.x, self.y, self.id
    for i = 1, #objects do
      local object = objects[i]
      if object.id ~= id then
        local ox = object.x
        local dx = x - ox
        if dx > -range and dx < range then
          local oy = object.y
          local dy = y - oy
          local distance = math.sqrt(dx*dx + dy*dy)
          if dy > -range and dy < range and distance < range then
            local nx, ny = dx, dy
            if not (dx > -0.0001 and dx < 0.0001 and dy > -0.0001 and dy < 0.0001) then
              nx, ny = dx/distance, dy/distance
            end
            local length = math.sqrt(nx*nx + ny*ny)
            if length ~= 0 then
              fx, fy = fx + rs*(nx/length), fy + rs*(ny/length)
            end
          end
        end
      end
    end
    return fx, fy
  end
  local function separate(self, rs, classes, weight)
    self.separating = true
    local fx, fy = 0, 0
    local range = 2*rs
    local neighbors = enemyGrid.query(self, rs, classes)
    if O.native then return O.native.separate(self, rs, neighbors or classes, weight, neighbors ~= nil) end
    if neighbors then
      fx, fy = accumulate(self, rs, range, neighbors, fx, fy)
      self.separation_f:set(fx*(weight or 1), fy*(weight or 1))
      return
    end
    -- Same class/object order as the original flattened copies, without copies.
    for _, class in ipairs(classes) do
      local objects = self.group.objects.by_class[class]
      if objects then fx, fy = accumulate(self, rs, range, objects, fx, fy) end
    end
    self.separation_f:set(fx*(weight or 1), fy*(weight or 1))
  end
  local function force(self)
    if O.native then return O.native.steering_force(self) end
    local x, y = 0, 0
    -- Preserve addition order and all observable force/flag fields.
    if self.seeking then x, y = x + self.seek_f.x, y + self.seek_f.y end
    if self.fleeing then x, y = x + self.flee_f.x, y + self.flee_f.y end
    if self.pursuing then x, y = x + self.pursuit_f.x, y + self.pursuit_f.y end
    if self.evading then x, y = x + self.evade_f.x, y + self.evade_f.y end
    if self.wandering then x, y = x + self.wander_f.x, y + self.wander_f.y end
    if self.path_following then x, y = x + self.path_follow_f.x, y + self.path_follow_f.y end
    if self.separating then x, y = x + self.separation_f.x, y + self.separation_f.y end
    if self.aligning then x, y = x + self.alignment_f.x, y + self.alignment_f.y end
    if self.cohesing then x, y = x + self.cohesion_f.x, y + self.cohesion_f.y end
    self.seeking, self.fleeing, self.pursuing, self.evading, self.wandering = false, false, false, false, false
    self.path_following, self.separating, self.aligning, self.cohesing = false, false, false, false
    local scale = (x == 0 and y == 0) and 1 or self.max_f*self.max_f/(x*x + y*y)
    scale = scale > 1 and 1 or math.sqrt(scale)
    self.steering_force.x, self.steering_force.y = x*scale, y*scale
    return self.steering_force
  end
  local function steering(self, dt)
    if not self.steerable or not self.steering_enabled then return end
    if O.native and self.body and type(self.body) == 'userdata' and
      self.calculate_steering_force == force and self.calculate_applied_force == Physics.calculate_applied_force and
      self.calculate_applied_impulse == Physics.calculate_applied_impulse and self.apply_force == Physics.apply_force and
      self.get_velocity == Physics.get_velocity and self.set_velocity == Physics.set_velocity then
      return O.native.steering_update(self, self.body)
    end
    local steeringForce = self:calculate_steering_force(dt):div(self.mass)
    local appliedForce = self:calculate_applied_force(dt):div(self.mass)
    local appliedImpulse = self:calculate_applied_impulse(dt):div(self.mass)
    self:apply_force(steeringForce.x + appliedForce.x, steeringForce.y + appliedForce.y)
    local vx, vy = self:get_velocity()
    local scale = (vx == 0 and vy == 0) and 1 or self.max_v*self.max_v/(vx*vx + vy*vy)
    scale = scale > 1 and 1 or math.sqrt(scale)
    vx, vy = vx*scale, vy*scale
    self:set_velocity(vx + appliedImpulse.x, vy + appliedImpulse.y)
    local lengthSquared = vx*vx + vy*vy
    if lengthSquared > 0.00001 then
      local inverseLength = 1/math.sqrt(lengthSquared)
      self.heading.x, self.heading.y = vx*inverseLength, vy*inverseLength
      self.side.x, self.side.y = -self.heading.y, self.heading.x
    end
    self.apply_force_f.x, self.apply_force_f.y = 0, 0
  end
  local function wander(self, rs, distance, jitter, weight)
    self.wandering = true
    local rx, ry = random:float(-1, 1)*(jitter or 20), random:float(-1, 1)*(jitter or 20)
    local target = self.wander_target
    local tx, ty = target.x + rx, target.y + ry
    if not (tx > -0.0001 and tx < 0.0001 and ty > -0.0001 and ty < 0.0001) then
      local scale = 1/math.sqrt(tx*tx + ty*ty)
      tx, ty = tx*scale, ty*scale
    end
    tx, ty = tx*(rs or 40), ty*(rs or 40)
    target.x, target.y = tx, ty
    local x, y = tx + (distance or 40), ty
    local heading, side = self.heading, self.side
    local worldX = heading.x*x + side.x*y + self.x
    local worldY = heading.y*x + side.y*y + self.y
    self.wander_f.x, self.wander_f.y = (worldX - self.x)*(weight or 1), (worldY - self.y)*(weight or 1)
  end
  -- Mixins are copied by Object:implement; update the concrete classes too.
  for _, class in ipairs({Physics, Seeker, Player, EnemyCritter, Critter, Automaton, Overlord}) do
    if class.wander == oldWander then class.wander = wander end
    if class.steering_separate == oldSeparate then class.steering_separate = separate end
    if class.steering_update == oldSteering then class.steering_update = steering end
    if class.calculate_steering_force == oldForce then class.calculate_steering_force = force end
  end
end

function O.installPhysics()
  local oldPosition = Physics.get_position
  local oldUpdate = Physics.update_position
  local function position(self)
    if self.body then
      self.x, self.y = self.body:getPosition()
      enemyGrid.moved(self)
      return self.x, self.y
    end
  end
  local function update(self)
    if self.body then self.x, self.y = self.body:getPosition(); enemyGrid.moved(self) end
    return self
  end
  -- get_position used to read the same native body position twice.
  for _, class in pairs(_G) do
    if type(class) == 'table' and rawget(class, 'get_position') == oldPosition then
      class.get_position = position
    end
    if type(class) == 'table' and rawget(class, 'update_position') == oldUpdate then class.update_position = update end
  end
end

function O.installNative()
  local configured, config = pcall(require, 'port_config')
  if not configured or not config.native then return end
  local native = assert(require('snkrx_native'), 'Native configuration requires the custom runtime')
  O.native = config.native_math ~= false and native or nil
  local oldUid, oldInt, oldFloat = Random.uid, Random.int, Random.float
  function Random:uid()
    if self.int == oldInt and type(self.generator) == 'userdata' then return native.uid(self.generator) end
    return oldUid(self)
  end
  if not O.native then return end
  local oldWander = Physics.wander
  local function wander(self, rs, distance, jitter, weight)
    if random.float == oldFloat and type(random.generator) == 'userdata' then
      return O.native.wander(self, rs, distance, jitter, weight, random.generator)
    end
    return oldWander(self, rs, distance, jitter, weight)
  end
  for _, class in ipairs({Physics, Seeker, Player, EnemyCritter, Critter, Automaton, Overlord}) do
    if class.wander == oldWander then class.wander = wander end
  end
end

function O.installGraphics()
  local textCaches, batchesAvailable = {}, love.graphics.newTextBatch ~= nil
  local function printText(text, font, x, y, r, sx, sy, ox, oy)
    if batchesAvailable and type(text) == 'string' and #text <= 128 then
      local cache = textCaches[font]
      if not cache then cache = {count = 0}; textCaches[font] = cache end
      local batch = cache[text]
      if not batch and cache.count < 128 then
        local ok, result = pcall(love.graphics.newTextBatch, font, text)
        if ok then batch = result; cache[text] = batch; cache.count = cache.count + 1
        else batchesAvailable = false end
      end
      if batch then love.graphics.draw(batch, x, y, r, sx, sy, ox, oy); return end
    end
    love.graphics.print(text, font, x, y, r, sx, sy, ox, oy)
  end
  -- SNKRX pushes the same transform for every glyph, usually an identity.
  -- Keep the stack entry while avoiding five needless native matrix calls.
  function graphics.push(x, y, r, sx, sy)
    love.graphics.push()
    x, y, r, sx = x or 0, y or 0, r or 0, sx or 1
    sy = sy or sx
    if r == 0 and sx == 1 and sy == 1 then return end
    love.graphics.translate(x, y)
    if sx ~= 1 or sy ~= 1 then love.graphics.scale(sx, sy) end
    if r ~= 0 then love.graphics.rotate(r) end
    love.graphics.translate(-x, -y)
  end
  function graphics.print(text, font, x, y, r, sx, sy, ox, oy, color)
    if not color then
      printText(text, font.font, x, y, r or 0, sx or 1, sy or 1, ox or 0, oy or 0)
      return
    end
    local previousR, g, b, a = love.graphics.getColor()
    love.graphics.setColor(color.r, color.g, color.b, color.a)
    printText(text, font.font, x, y, r or 0, sx or 1, sy or 1, ox or 0, oy or 0)
    love.graphics.setColor(previousR, g, b, a)
  end
end

-- All followers query the same leader's history during one fixed update.
-- Extend one prefix of distances only as far as needed, then search it.
function O.followPoint(parent, distance)
  local positions = parent.previous_positions
  local cache = parent._followDistances
  if not cache or cache.frame ~= frame or cache.positions ~= positions or
      cache.head ~= positions[1] or cache.x ~= parent.x or cache.y ~= parent.y then
    cache = {frame = frame, positions = positions, head = positions[1],
      x = parent.x, y = parent.y, sums = {}, count = 0, total = 0, previous = parent}
    parent._followDistances = cache
  end
  while cache.count < #positions and (cache.count == 0 or cache.total < distance) do
    local i = cache.count + 1
    local point, previous = positions[i], cache.previous
    cache.total = cache.total + math.distance(previous.x, previous.y, point.x, point.y)
    cache.sums[i], cache.count, cache.previous = cache.total, i, point
  end
  if cache.count == 0 or cache.total < distance then return end
  local low, high = 1, cache.count
  while low < high do
    local middle = math.floor((low + high)/2)
    if cache.sums[middle] >= distance then high = middle else low = middle + 1 end
  end
  return positions[low - 1]
end

function O.install()
  if Object then O.installTypes() end
  -- Warm the shared curves during boot, before spawning the first enemy.
  local curves = require('stat_curves')
  for _, kind in ipairs({'boss', 'seeker', 'critter'}) do curves.get(kind, 150) end
  if graphics then O.installGraphics() end
  if Physics then O.installSteering() end
  if Physics then O.installPhysics() end
  if Group then O.installGroups() end
  if HPBar and EffectBar then O.installBars() end
  if Random and Physics then O.installNative() end
  local bind = Input.bind
  function Input:bind(action, keys)
    local bySource = self._actionsBySource
    if not bySource then bySource = {}; self._actionsBySource = bySource end
    if self[action] and self[action]._bindings then
      for _, binding in ipairs(self[action]._bindings) do
        bySource[binding[2]][binding[1]][action] = nil
      end
    end
    local result = bind(self, action, keys)
    local mouse, gamepad = {}, {}
    for _, key in ipairs(self.mouse_buttons) do mouse[key] = true end
    for _, key in ipairs(self.gamepad_buttons) do gamepad[key] = true end
    local compiled = {}
    for _, key in ipairs(self[action].keys) do
      local source = mouse[key] and 'mouse_state' or gamepad[key] and 'gamepad_state' or 'keyboard_state'
      compiled[#compiled + 1] = {key, source, 'previous_' .. source}
      bySource[source] = bySource[source] or {}
      bySource[source][key] = bySource[source][key] or {}
      bySource[source][key][action] = true
    end
    self[action]._bindings = compiled
    self._inputInitialized = false
    return result
  end
  local function copyInto(previous, current)
    for key in pairs(previous) do if current[key] == nil then previous[key] = nil end end
    for key, value in pairs(current) do previous[key] = value end
  end
  function Input:update()
    local active, settling = self._settlingActions or {}, {}
    if not self._inputInitialized then
      for _, name in ipairs(self.actions) do active[name] = true end
      self._inputInitialized = true
    end
    for _, source in ipairs({'mouse_state', 'gamepad_state', 'keyboard_state'}) do
      local current, previous = self[source], self['previous_' .. source]
      local indexed = self._actionsBySource[source] or {}
      local function changed(key)
        for name in pairs(indexed[key] or {}) do active[name], settling[name] = true, true end
      end
      for key, value in pairs(current) do if previous[key] ~= value then changed(key) end end
      for key in pairs(previous) do if current[key] == nil then changed(key) end end
    end
    -- A changed binding is evaluated now and again next tick, so pressed and
    -- released settle with exactly the original false/nil semantics.
    for name in pairs(active) do
      local action = self[name]
      local pressed, down, released = false, false, false
      local bindings = action._bindings
      if #bindings == 1 then
        local binding = bindings[1]
        local key = binding[1]
        local current, previous = self[binding[2]][key], self[binding[3]][key]
        pressed, down, released = current and not previous, current, not current and previous
      else
        for _, binding in ipairs(bindings) do
          local key = binding[1]
          local current, previous = self[binding[2]][key], self[binding[3]][key]
          pressed = pressed or (current and not previous)
          down = down or current
          released = released or (not current and previous)
        end
      end
      action.pressed, action.down, action.released = pressed, down, released
    end
    self._settlingActions = settling
    copyInto(self.previous_mouse_state, self.mouse_state)
    copyInto(self.previous_gamepad_state, self.gamepad_state)
    copyInto(self.previous_keyboard_state, self.keyboard_state)
    self.mouse_state.wheel_up, self.mouse_state.wheel_down = false, false
  end

  local setText = Text.set_text
  local formatText = Text.format_text
  local layoutFields = {'raw_text', 'alignment', 'alignment_width', 'height_multiplier',
    'height_offset', 'sx', 'sy', 'font', 'characters'}
  function Text:format_text()
    -- Upstream global tags animate color/offsets, leaving glyph layout intact.
    -- Custom tag sets retain the original per-update layout behavior.
    if self.text_tags ~= global_text_tags then return formatText(self) end
    local cache, changed = self._layout, false
    if not cache or cache.lines ~= self.lines or #cache ~= #self.lines then changed = true
    else
      for i, line in ipairs(self.lines) do
        local saved = cache[i]
        if saved.fontHeight ~= line.font.h then changed = true; break end
        for _, key in ipairs(layoutFields) do
          if saved[key] ~= line[key] then changed = true; break end
        end
        if changed then break end
      end
    end
    if not changed then return end
    formatText(self)
    cache = {lines = self.lines}
    for i, line in ipairs(self.lines) do
      local saved = {fontHeight = line.font.h}
      for _, key in ipairs(layoutFields) do saved[key] = line[key] end
      cache[i] = saved
    end
    self._layout = cache
  end
  local function compileTags(text)
    text._tagSource = text.text_tags
    for _, line in ipairs(text.lines) do
      for _, character in ipairs(line.characters) do
        local actions = {}
        -- Match the original pairs()/tag order, including duplicate tags.
        for key, tagObject in pairs(text.text_tags) do
          for _, tag in ipairs(character.tags) do
            if key == tag then actions[#actions + 1] = tagObject.actions end
          end
        end
        character._actions = actions
      end
    end
  end
  function Text:set_text(data)
    setText(self, data)
    compileTags(self)
  end
  function Text:update(dt)
    self.t:update(dt)
    self:format_text()
    if self._tagSource ~= self.text_tags then compileTags(self) end
    for _, line in ipairs(self.lines) do
      for i, character in ipairs(line.characters) do
        for _, actions in ipairs(character._actions) do
          if actions.update then actions.update(character, dt, i, self) end
        end
      end
    end
  end
  function Text:draw(x, y, r, sx, sy)
    if self._tagSource ~= self.text_tags then compileTags(self) end
    local identity = (not r or r == 0) and (not sx or sx == 1) and (not sy or sy == 1)
    for _, line in ipairs(self.lines) do
      for i, character in ipairs(line.characters) do
        for _, actions in ipairs(character._actions) do
          if actions.draw then actions.draw(character, i, self) end
        end
        -- Keep the original draw-action/transform ordering for custom tags.
        if not identity then graphics.push(x, y, r, sx, sy) end
        graphics.print(character.character, line.font, x + character.x - self.w/2,
          y + character.y - self.h/2, character.r or 0, character.sx or 1,
          character.sy or character.sx or 1, character.ox or 0, character.oy or 0)
        if not identity then graphics.pop() end
        graphics.set_color(self.white)
      end
    end
  end
end
return O
