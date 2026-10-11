function love.conf(t)
  t.identity = 'snkrx3ds-original'
  t.window.title = 'SNKRX / New 3DS'
  t.window.width, t.window.height = 400, 500
  -- Load audio under pcall in love.load so a missing console DSP firmware
  -- can be reported without preventing the game from starting.
  t.modules.audio, t.modules.sound = false, true
end
