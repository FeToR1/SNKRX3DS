local T = {frames = 0}
function T.install()
  local load = love.load
  function love.load(...)
    load(...)
    love.filesystem.write('benchmark.txt', 'running\nstatic rounded-rectangle fixture\n')
  end
  function love.update(dt)
    local metrics = require('metrics')
    metrics.current = {dt = dt, update = 0, draw = 0, physics = 0, begin = 0, steps = 0, debt = 0}
    T.frames = T.frames+1
    if T.frames > 30 then require('metrics').sample('rounded-fixture', 0, 300, 0, 0) end
    if T.frames == 180 then
      local native = require('snkrx_native')
      for _, screen in ipairs({'top', 'bottom'}) do
        local bytes, w, h = native.framebuffer(screen)
        love.filesystem.write('render-' .. screen .. '.bgr', bytes)
        love.filesystem.write('render-' .. screen .. '.size', w .. ',' .. h)
      end
      require('metrics').report()
      love.filesystem.write('benchmark.txt', 'complete\nPASS: 180-frame static renderer fixture and framebuffer capture\n')
      love.event.quit()
    end
  end
  function love.draw(screen)
    local started = love.timer.getTime()
    local columns = screen == 'bottom' and 16 or 20
    for row = 0, 14 do
      for col = 0, columns-1 do
        local i = row*columns+col
        love.graphics.setColor((i%7)/6, (i%5)/4, (i%3)/2, 1)
        local w, h = 12+i%7, 9+i%5
        love.graphics.rectangle(i%5 == 0 and 'line' or 'fill', col*20+1, row*16+1, w, h, 1+i%8, 1+i%6)
      end
    end
    local metrics = require('metrics')
    metrics.current.draw = metrics.current.draw + love.timer.getTime() - started
  end
end
return T
