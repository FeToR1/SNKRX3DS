local root = love.filesystem.getSource() .. '/../..'
package.path = root .. '/port/?.lua;' .. package.path
local A = require('audio')
local result
function love.load()
  local ok, reason = xpcall(function()
    A.available = true
    local loadSource, loads = love.audio.newSource, {}
    love.audio.newSource = function(path, kind)
      loads[#loads+1] = kind
      local file = assert(io.open(root .. '/upstream/SNKRX/' .. path, 'rb'))
      local bytes = file:read('*a'); file:close()
      return loadSource(love.filesystem.newFileData(bytes, path), kind)
    end
    A.install()
    local tag = SoundTag(); tag.volume = .5
    local sound = Sound('Switch.ogg', {tags = {tag}})
    local song = Sound('Kubbi - Ember - 01 Pathfinder.ogg', {tags = {tag}})
    assert(#loads == 0, 'Sound definitions decode assets eagerly')
    local first = sound:play{volume = .4, pitch = .9}
    assert(first:isPlaying() and math.abs(first.source:getVolume()-.2) < 1e-6)
    local second = sound:play{volume = .6}
    assert(#loads == 1 and loads[1] == 'static' and first.source ~= second.source, 'SFX cache/overlap failed')
    tag.volume = 0; A.update()
    assert(first.source:getVolume() == 0 and second.source:getVolume() == 0, 'Tag mute did not reach existing voices')
    tag.volume = .8; first.volume = .7; first.pitch = .75; A.update()
    assert(math.abs(first.source:getVolume()-.56) < 1e-6 and math.abs(first.source:getPitch()-.75) < 1e-6)
    first:pause(); assert(not first:isStopped() and not first:isPlaying())
    first:resume(); assert(first:isPlaying())
    for _ = 1, 20 do sound:play() end
    assert(#A.voices <= A.limit, 'SFX voice budget was exceeded')
    local music = song:play{volume = .5}
    assert(loads[#loads] == 'stream' and music:isPlaying(), 'Music was decoded statically or did not play')
    local nextSong = song:play{volume = .5}
    assert(music:isStopped() and nextSong:isPlaying(), 'Previous music stream was retained')
    A.stop(); assert(#A.voices == 0 and next(A.cache) == nil)
    A.available = false
    local unavailable = song:play()
    assert(not unavailable:isStopped(), 'Missing DSP repeatedly requests a new random song')
    unavailable:stop(); assert(unavailable:isStopped())
    result = 'PASS: real OGG playback, lazy shared SFX, streaming music, mute/volume/pitch, pause/resume, voice budget, shutdown and missing-device fallback\n'
  end, debug.traceback)
  local report = assert(io.open(root .. '/build/audio-test-result.txt', 'w'))
  report:write(ok and result or reason); report:close()
  love.event.quit(ok and 0 or 1)
end
