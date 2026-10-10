local root = love.filesystem.getSource() .. '/../..'
package.path = root .. '/upstream/SNKRX/?.lua;' .. root .. '/port/?.lua;' .. package.path
function love.load()
  local ok, reason = xpcall(function()
    -- Desktop LÖVE 11 calls the same retained text API newText.
    love.graphics.newTextBatch = love.graphics.newText
    graphics = {}
    require('optimizations').installGraphics()
    local fonts = {{font = love.graphics.newFont(12)}, {font = love.graphics.newFont(18)}}
    local function render(optimized, tick)
      local canvas = love.graphics.newCanvas(220, 120)
      love.graphics.setCanvas(canvas); love.graphics.clear(0, 0, 0, 0)
      love.graphics.setColor(0.8, 0.6, 0.4, 0.7)
      local font = fonts[tick%2 + 1]
      local text = tick%2 == 0 and 'SNKRX 3DS / 0123456789' or 'A'
      local r, sx, sy = tick%3 == 0 and 0.17 or 0, tick%5 == 0 and 1.1 or 1, 0.9
      local color = tick%2 == 0 and {r = 0.2, g = 0.7, b = 0.9, a = 0.8} or nil
      if optimized then
        graphics.push(100, 60, r, sx, sy)
        graphics.print(text, font, 20, 35, 0.1, 0.8, 1.2, 2, 3, color)
        love.graphics.pop()
      else
        love.graphics.push(); love.graphics.translate(100, 60); love.graphics.scale(sx, sy)
        love.graphics.rotate(r); love.graphics.translate(-100, -60)
        if color then love.graphics.setColor(color.r, color.g, color.b, color.a) end
        love.graphics.print(text, font.font, 20, 35, 0.1, 0.8, 1.2, 2, 3)
        if color then love.graphics.setColor(0.8, 0.6, 0.4, 0.7) end
        love.graphics.pop()
      end
      local state = {love.graphics.getColor()}
      love.graphics.setCanvas()
      local data = canvas:newImageData()
      return data:getString(), table.concat(state, ',')
    end
    for tick = 1, 30 do
      local pixels, color = render(false, tick)
      local batchPixels, batchColor = render(true, tick)
      assert(color == batchColor, 'Text batch changes draw color')
      -- Retained vertices quantize color slightly differently from immediate
      -- text: allow one 8-bit channel step, checking every pixel including alpha.
      for i = 1, #pixels do
        assert(math.abs(pixels:byte(i) - batchPixels:byte(i)) <= 1,
          'Text batch raster differs at case ' .. tick .. ', byte ' .. i)
      end
    end
    require('engine.datastructures.string')
    require('engine.datastructures.table')
    require('engine.math.math')
    require('engine.game.object')
    require('engine.graphics.color')
    require('engine.game.trigger')
    require('engine.game.input')
    require('engine.graphics.text')
    local originalDraw = Text.draw
    require('optimizations').install()
    graphics.pop = love.graphics.pop
    graphics.set_color = function(c) love.graphics.setColor(c.r, c.g, c.b, c.a) end
    local font = {font = love.graphics.newFont(12), h = 12}
    font.get_text_width = function(self, text) return self.font:getWidth(text) end
    local tags = {color = TextTag{draw = function() love.graphics.setColor(0.3, 0.8, 0.5, 0.7) end}}
    local text = Text({{text = '[color]FPS 60[] test', font = font}}, tags)
    local function renderText(optimized, r, sx, sy)
      local canvas = love.graphics.newCanvas(220, 120)
      love.graphics.setCanvas(canvas); love.graphics.clear(0, 0, 0, 0)
      love.graphics.setColor(0.8, 0.6, 0.4, 0.7)
      if optimized then text:draw(100, 60, r, sx, sy) else originalDraw(text, 100, 60, r, sx, sy) end
      local state = {love.graphics.getColor()}
      local transformed = {love.graphics.transformPoint(20, 30)}
      love.graphics.setCanvas()
      return canvas:newImageData():getString(), table.concat(state, ','), table.concat(transformed, ',')
    end
    for _, transform in ipairs({{}, {0, 1, 1}, {0, 1, 2}, {0.2, 0.8, 1.1}}) do
      local a, colorA, pointA = renderText(false, unpack(transform))
      local b, colorB, pointB = renderText(true, unpack(transform))
      assert(a == b and colorA == colorB and pointA == pointB, 'Identity text transform changes pixels or graphics state')
    end
  end, debug.traceback)
  local file = assert(io.open(root .. '/build/render-test-result.txt', 'w'))
  file:write(ok and 'PASS: retained text/transforms match raster within 1/255 per channel and preserve draw color\n' or reason)
  file:close()
  love.event.quit(ok and 0 or 1)
end
