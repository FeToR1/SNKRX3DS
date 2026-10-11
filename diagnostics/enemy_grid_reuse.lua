-- A current-position index for the stock Seeker/EnemyCritter separation query.
-- Update entries whenever the physics mixin reads a position, including enemies
-- that are pushed and do not call steering_separate themselves this tick.
-- Diagnostic variant: reuse per-group entries and per-actor query arrays.
local G = {}
local cellSize = 32
local function finite(x) return x == x and x > -math.huge and x < math.huge end
local function bucketFor(index, class, cx, cy)
  local cells = index.classes[class]
  if not cells then cells = {}; index.classes[class] = cells end
  local column = cells[cx]
  if not column then column = {}; cells[cx] = column end
  local bucket = column[cy]
  if not bucket then bucket = {}; column[cy] = bucket end
  return bucket
end
local function relocate(index, entry)
  local object = entry.object
  local cx, cy
  if finite(object.x) and finite(object.y) then
    cx, cy = math.floor(object.x/cellSize), math.floor(object.y/cellSize)
  end
  if cx == entry.cx and cy == entry.cy then return end
  local bucket = entry.bucket
  if bucket then
    local last = bucket[#bucket]
    bucket[entry.slot], last.slot = last, entry.slot
    bucket[#bucket] = nil
  end
  entry.cx, entry.cy, entry.bucket, entry.slot = cx, cy, nil, nil
  if cx then
    bucket = bucketFor(index, entry.class, cx, cy)
    entry.bucket, entry.slot = bucket, #bucket + 1
    bucket[entry.slot] = entry
  end
end
function G.add(group, object)
  local index = group._enemyGrid
  if not index or index.frame ~= frame then return end
  local class = getmetatable(object)
  if class ~= Seeker and class ~= EnemyCritter then return end
  local entry = {object = object, class = class, rank = #group.objects.by_class[class]}
  index.entries[object] = entry
  relocate(index, entry)
end
function G.moved(object)
  local index = object.group and object.group._enemyGrid
  if index and index.frame == frame then
    local entry = index.entries[object]
    if entry then relocate(index, entry) end
  end
end
function G.query(self, radius, classes)
  local group = self.group
  local byClass = group.objects.by_class
  local seekers, critters = byClass[Seeker], byClass[EnemyCritter]
  local count = (seekers and #seekers or 0) + (critters and #critters or 0)
  if count < 40 then return end
  if not frame or not group.world or not main or not main.current or
      classes ~= main.current.enemies or radius <= 0 or radius > 32 or
      not finite(self.x) or not finite(self.y) then return end
  for _, class in ipairs(classes) do if class ~= Seeker and class ~= EnemyCritter then return end end
  local index = group._enemyGrid
  if not index or index.frame ~= frame then
    index = index or {entries = {}, classes = {}}
    index.frame=frame
    group._enemyGrid=index
    for _, class in ipairs({Seeker, EnemyCritter}) do
      for rank, object in ipairs(group.objects.by_class[class] or {}) do
        local entry=index.entries[object]
        if not entry then
          entry={object=object,class=class}; index.entries[object]=entry
        end
        entry.rank,entry.seen=rank,frame
        relocate(index,entry)
      end
    end
    for object,entry in pairs(index.entries) do
      if entry.seen~=frame then
        local bucket=entry.bucket
        if bucket then
          local last=bucket[#bucket]
          bucket[entry.slot],last.slot=last,entry.slot
          bucket[#bucket]=nil
        end
        index.entries[object]=nil
      end
    end
  end
  G.moved(self)
  local x1, x2 = math.floor((self.x - 2*radius)/cellSize), math.floor((self.x + 2*radius)/cellSize)
  local y1, y2 = math.floor((self.y - 2*radius)/cellSize), math.floor((self.y + 2*radius)/cellSize)
  local result = self._separationNeighbors or {}
  self._separationNeighbors=result
  for i=#result,1,-1 do result[i]=nil end
  local candidates=self._separationCandidates or {}
  self._separationCandidates=candidates
  for _, class in ipairs(classes) do
    for i=#candidates,1,-1 do candidates[i]=nil end
    local cells = index.classes[class]
    if cells then
      for cx = x1, x2 do
        local column = cells[cx]
        if column then
          for cy = y1, y2 do
            local bucket = column[cy]
            if bucket then for _, entry in ipairs(bucket) do candidates[#candidates + 1] = entry end end
          end
        end
      end
    end
    -- Bucket movement changes order; restore the original by_class order so
    -- floating-point force accumulation and duplicate class queries match.
    table.sort(candidates, function(a, b) return a.rank < b.rank end)
    for _, entry in ipairs(candidates) do result[#result + 1] = entry.object end
  end
  return result
end
return G
