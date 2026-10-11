-- Actual CTR Sources and NDSP; the emulator SD must contain the user's DSP firmware.
local T = {}
function T.install()
  local function stage(name) love.filesystem.write('audio-status.txt', name .. '\n') end
  local load = love.load
  function love.load(...)
    load(...)
    local ok, result = xpcall(function()
      local audio = require('audio')
      stage('device')
      assert(audio.available, audio.failure or 'Audio device is unavailable')
      assert(main_song_instance and main_song_instance:isPlaying(), 'Initial music did not play')
      local song = main_song_instance.source
      stage('music-pitch')
      assert(song:getType() == 'stream', 'Music source is not streaming')
      song:setPitch(.7); assert(math.abs(song:getPitch()-.7) < 1e-6, 'CTR pitch getter/setter differ')
      local clone = song:clone()
      stage('music-clone')
      assert(math.abs(clone:getPitch()-.7) < 1e-6, 'Clone lost pitch'); clone:release()
      main_song_instance:pause()
      stage('music-pause')
      assert(not main_song_instance:isPlaying() and not main_song_instance:isStopped(), 'CTR pause failed')
      main_song_instance:resume(); assert(main_song_instance:isPlaying(), 'CTR resume failed')
      local oldVolume = sfx.volume
      stage('sfx-create')
      local first = ui_switch1:play{volume = .5, pitch = .8}
      assert(first:isPlaying() and first.source:getType() == 'static', 'Real SFX source did not play')
      stage('sfx-volume')
      sfx.volume = 0; audio.update(); assert(first.source:getVolume() == 0, 'Existing voice did not mute')
      sfx.volume = .6; first.volume = .4; first.pitch = .9; audio.update()
      assert(math.abs(first.source:getVolume()-.24) < 1e-5, 'CTR tag volume did not apply')
      assert(math.abs(first.source:getPitch()-.9) < 1e-6, 'CTR voice pitch did not apply')
      first:pause(); assert(not first:isStopped()); first:resume()
      stage('voice-budget')
      for _ = 1, 20 do ui_switch1:play() end
      assert(#audio.voices <= audio.limit+1, 'Voice budget includes too many effects')
      sfx.volume = oldVolume
      audio.stop(); assert(#audio.voices == 0 and next(audio.cache) == nil)
      stage('complete')
      return 'complete\nPASS: NDSP music stream and static OGG playback, pitch/clone, pause/resume, active-voice mute/volume, bounded voices and shutdown\n'
    end, debug.traceback)
    love.filesystem.write('benchmark.txt', ok and result or 'failed: '..result)
    love.event.quit(ok and 0 or 1)
  end
end
return T
