-- Keep the upstream game intact; only replace its optional Steam integration.
package.preload.luasteam = function()
  local function noop() return true end
  return {
    init = noop, shutdown = noop, runCallbacks = noop,
    friends = {setRichPresence = noop},
    userStats = {
      requestCurrentStats = noop, setAchievement = noop,
      storeStats = noop, resetAllStats = noop,
    },
  }
end

require 'snkrx'

-- Separate saves from the Steam version and start in a comfortable window.
function love.run()
  return engine_run({
    game_name = 'SNKRX-source-preview',
    window_width = 960,
    window_height = 540,
  })
end
