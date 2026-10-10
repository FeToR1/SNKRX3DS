-- Platform changes for the first boot of upstream SNKRX, not replacement gameplay.
local M = {}
local function noop() end

function M.install()
  love.graphics.newShader = function() return {send = noop} end
  love.graphics.setShader = noop
  package.preload.luasteam = function()
    return {init = function() return false end, shutdown = noop, runCallbacks = noop,
      friends = {setRichPresence = noop}, userStats = {requestCurrentStats = noop,
      setAchievement = noop, storeStats = noop, resetAllStats = noop}}
  end
  -- Do not allocate/decode the desktop game's complete music/SFX library at boot.
  package.preload['engine.sound'] = function()
    SoundTag = function() return {volume = 0.5} end
    Sound = function()
      return {play = function(_, options)
        local instance = options or {}
        instance.volume, instance.pitch = instance.volume or 1, instance.pitch or 1
        instance.stop = function(self) self.stopped = true end
        instance.pause = noop
        instance.isStopped = function(self) return self.stopped or false end
        instance.isPlaying = function(self) return not self.stopped end
        return instance
      end, stop = noop}
    end
    Effect = noop
  end
  -- The first boot deliberately renders directly, without desktop postprocessing.
  package.preload['engine.graphics.canvas'] = function()
    Canvas = Object:extend()
    function Canvas:init(w, h) self.w, self.h = w, h end
    Canvas.draw, Canvas.draw2, Canvas.draw_to = noop, noop, noop
    Canvas.set, Canvas.unset, Canvas.clear = noop, noop, noop
  end
  package.preload['engine.graphics.shader'] = function()
    Shader = Object:extend()
    Shader.init, Shader.set, Shader.unset, Shader.send = noop, noop, noop, noop
  end

  if love.graphics.set3D then
    local traceAssets = love.filesystem.getInfo('profile.enabled') ~= nil
    local newFont, newImage = love.graphics.newFont, love.graphics.newImage
    love.graphics.newFont = function(path, size)
      return newFont(type(path) == 'string' and (size or 8) or path)
    end
    love.graphics.newImage = function(path, ...)
      if type(path) == 'string' then path = path:gsub('%.png$', '.t3x') end
      if traceAssets then love.filesystem.write('asset-status.txt', tostring(path)) end
      return newImage(path, ...)
    end
  end

  -- LÖVE 12 binds physical properties to Shapes instead of separate Fixtures.
  -- Alias the userdata methods so upstream callbacks still receive native shapes.
  if not love.physics.newFixture then
    local chainDefinitions = setmetatable({}, {__mode = 'k'})
    local newChainShape = love.physics.newChainShape
    love.physics.newChainShape = function(loop, ...)
      local shape = newChainShape(loop, ...)
      chainDefinitions[shape] = {loop = loop, vertices = {...}}
      return shape
    end
    local function legacyMethods(value)
      local index = debug.getmetatable(value).__index
      assert(type(index) == 'table', 'Unexpected physics metatable')
      index.setUserData, index.getUserData = index.setUserdata, index.getUserdata
      index.getShape = function(self) return self end
      return value
    end
    love.physics.newFixture = function(body, shape, density)
      local kind, fixture = shape:getType()
      if kind == 'circle' then
        local x, y = shape:getPoint()
        fixture = love.physics.newCircleShape(body, x, y, shape:getRadius())
      elseif kind == 'polygon' then
        fixture = love.physics.newPolygonShape(body, {shape:getPoints()})
      elseif kind == 'edge' then
        fixture = love.physics.newEdgeShape(body, shape:getPoints())
      elseif kind == 'chain' then
        local definition = assert(chainDefinitions[shape], 'Missing legacy chain definition')
        fixture = newChainShape(body, definition.loop, unpack(definition.vertices))
      else error('Unsupported legacy shape: ' .. tostring(kind)) end
      fixture:setDensity(density or 1)
      return legacyMethods(fixture)
    end
    local newWorld = love.physics.newWorld
    love.physics.newWorld = function(...)
      local world = newWorld(...)
      local index = debug.getmetatable(world).__index
      index.queryBoundingBox = index.queryShapesInArea
      return world
    end
  end
end

function M.afterModules()
  require('optimizations').install()
  if love.graphics.set3D then
    -- Upstream eagerly loads every shop/passive icon. Read each texture on first
    -- use instead; PNG dimensions are recorded by the build before conversion.
    local sizes = require('image_sizes')
    function Image:init(name)
      self.asset_name = name
      local size = assert(sizes[name], 'Missing image dimensions: ' .. name)
      self.w, self.h = size[1], size[2]
    end
    function Image:load()
      if not self.image then self.image = love.graphics.newImage('assets/images/' .. self.asset_name .. '.t3x') end
    end
    local drawImage = Image.draw
    function Image:draw(...) self:load(); return drawImage(self, ...) end
    local initQuad = Quad.init
    function Quad:init(image, ...) image:load(); return initQuad(self, image, ...) end
  end
  -- The background Mesh and stencil stars belong to the disabled effects pass.
  -- They must not keep accumulating/updating while that pass is disabled.
  -- Run initialization without registering them, retaining upstream RNG calls.
  local initStar = Star.init
  function Star:init(args)
    local copy = table.shallow_copy(args)
    copy.group = nil
    initStar(self, copy)
  end
  function GradientImage:init() end
  function GradientImage:draw() end
  graphics.draw_with_mask = function(action) action() end
  graphics.draw_intersection = function(action1) action1() end
  function shared_draw(action) action() end
end
return M
