-- Lazy, bounded audio for the console. Keep the upstream Sound/Tag API,
-- stream music, and share decoded SFX buffers between concurrent voices.
local A = {voices = {}, cache = {}, stamp = 0, limit = 12, cacheLimit = 16}
local Instance = {}
function Instance:stop()
  if self.source then self.source:stop() end
  self.stopped, self.paused = true, false
end
function Instance:pause()
  if self.source then self.source:pause() end
  self.paused = true
end
function Instance:resume()
  if self.source and not self.stopped then self.source:play(); self.paused = false end
end
function Instance:isPlaying() return self.source and self.source:isPlaying() or false end
function Instance:isStopped() return self.stopped or (not self.paused and not self:isPlaying()) end
function A.update()
  for i = #A.voices, 1, -1 do
    local v = A.voices[i]
    if v:isStopped() then
      v:stop(); v.source:release(); v.source = nil; table.remove(A.voices, i)
    else
      local volume = v.volume * v.sound.volume
      for _, tag in ipairs(v.sound.tags) do volume = volume * tag.volume end
      for _, tag in ipairs(v.tags) do volume = volume * tag.volume end
      if v.appliedVolume ~= volume then v.source:setVolume(volume); v.appliedVolume = volume end
      local pitch = math.max(.05, v.pitch)
      if v.appliedPitch ~= pitch then
        if v.source.setPitch then v.source:setPitch(pitch) end
        v.appliedPitch = pitch
      end
    end
  end
end
local function source(path, streaming)
  if not A.available then return end
  if streaming then return love.audio.newSource(path, 'stream') end
  A.stamp = A.stamp + 1
  local entry = A.cache[path]
  if not entry then
    local count, oldest, oldestStamp = 0, nil, math.huge
    for name, cached in pairs(A.cache) do
      count = count+1
      if cached.stamp < oldestStamp then oldest, oldestStamp = name, cached.stamp end
    end
    if count >= A.cacheLimit then
      A.cache[oldest].source:release(); A.cache[oldest] = nil
    end
    entry = {source = love.audio.newSource(path, 'static')}; A.cache[path] = entry
  end
  entry.stamp = A.stamp
  return entry.source:clone()
end
function A.install()
  SoundTag = function(options) return {volume = options and options.volume or 1} end
  Sound = function(name, options)
    local sound = {path = 'assets/sounds/' .. name, tags = options and options.tags or {},
      volume = options and options.volume or 1, streaming = name:find('Kubbi', 1, true) ~= nil}
    function sound:play(options)
      options = options or {}
      A.update()
      if self.streaming then
        for _, v in ipairs(A.voices) do if v.sound.streaming then v:stop() end end
        A.update()
      else
        local count, oldest = 0
        for _, v in ipairs(A.voices) do
          if not v.sound.streaming then count = count+1; oldest = oldest or v end
        end
        if count >= A.limit then oldest:stop(); A.update() end
      end
      local v = setmetatable({source = source(self.path, self.streaming), sound = self,
        volume = options.volume or 1, pitch = options.pitch or 1, tags = options.tags or {}}, {__index = Instance})
      if not v.source then
        -- An unavailable device must not request a new random song every tick.
        v.paused = true
        return v
      end
      v.source:setLooping(options.loop or false)
      if options.seek then v.source:seek(options.seek) end
      A.voices[#A.voices+1] = v
      -- Apply volume before starting; new Sources are initially stopped.
      local volume = v.volume * self.volume
      for _, tag in ipairs(self.tags) do volume = volume * tag.volume end
      for _, tag in ipairs(v.tags) do volume = volume * tag.volume end
      v.source:setVolume(volume); v.appliedVolume = volume
      if v.source.setPitch then v.source:setPitch(math.max(.05, v.pitch)) end
      v.appliedPitch = math.max(.05, v.pitch)
      v.source:play()
      return v
    end
    function sound:stop() for _, v in ipairs(A.voices) do if v.sound == self then v:stop() end end end
    return sound
  end
  Effect = function() end -- Desktop effects are not exposed by the CTR backend.
end
function A.stop()
  for _, v in ipairs(A.voices) do v:stop() end
  A.update()
  for _, entry in pairs(A.cache) do entry.source:release() end
  A.cache = {}
end
return A
