-- Coarse, balanced scopes: no call/return-hook assumptions across Lua VMs.
local S={rows={},stack={}}
local clock
function S.install(realClock)
  clock=assert(realClock,'Scopes require the diagnostic clock, not virtual gameplay time')
  local function instrument(owner,method,label)
    local original=owner[method]
    local row={calls=0,inclusive=0,exclusive=0}; S.rows[label]=row
    local function wrapped(self,...)
      local scope={children=0}; local stack=S.stack
      stack[#stack+1]=scope
      local started=clock()
      -- These update methods return no observed values.
      original(self,...)
      local elapsed=clock()-started
      stack[#stack]=nil
      if stack[#stack] then stack[#stack].children=stack[#stack].children+elapsed end
      row.calls=row.calls+1; row.inclusive=row.inclusive+elapsed
      row.exclusive=row.exclusive+elapsed-scope.children
    end
    owner[method]=wrapped
    for _,class in pairs(_G) do
      if type(class)=='table' and rawget(class,method)==original then class[method]=wrapped end
    end
  end
  instrument(Unit,'calculate_stats','stats')
  instrument(GameObject,'update_game_object','common')
  instrument(Physics,'steering_separate','separation')
  instrument(Physics,'steering_update','steering')
  instrument(Physics,'wander','wander')
  instrument(Seeker,'update','enemy')
  instrument(Player,'update','player')
  instrument(Trigger,'update','timers')
end
function S.export()
  local rows={'scope,calls,inclusive_ms,exclusive_ms'}
  for label,row in pairs(S.rows) do rows[#rows+1]=string.format('%s,%d,%.6f,%.6f',label,row.calls,1000*row.inclusive,1000*row.exclusive) end
  love.filesystem.write('scopes.csv',table.concat(rows,'\n')..'\n')
end
return S
