-- The upstream LuaJIT statistical sampler, with an opt-in CTR timer port.
local P={phase='setup',rows={},overhead=0}
function P.start(clock)
  P.clock=clock; P.profile=require('jit.profile')
  P.profile.start('i4',function(thread,samples,vmstate)
    local started=clock()
    local stack=P.profile.dumpstack(thread,'plZ;',8):gsub('[\r\n,]',' ')
    local key=P.phase..','..vmstate..','..stack
    P.rows[key]=(P.rows[key] or 0)+samples
    P.overhead=P.overhead+clock()-started
  end)
end
function P.export()
  P.profile.stop()
  local rows={'phase,vmstate,stack,samples'}; local total=0
  for key,n in pairs(P.rows) do rows[#rows+1]=key..','..n; total=total+n end
  assert(total>0,'CTR profiling timer produced no samples')
  love.filesystem.write('time-profile.csv',table.concat(rows,'\n')..'\n')
  love.filesystem.write('time-profile.txt',string.format('samples=%d\ninterval_ms=4\ncallback_ms=%.6f\nmetric=elapsed residency; native states include waits\n',total,1000*P.overhead))
end
return P
