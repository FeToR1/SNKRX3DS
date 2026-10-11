-- The only production entry point into the optional C++ module.
-- Platform services remain available when acceleration is compiled out.
local B = {}
local module
function B.get()
  if not module then
    module = assert(require('snkrx_native'), 'This build requires the SNKRX runtime')
    assert(module.version == '1', 'Unsupported SNKRX native API')
  end
  return module
end
function B.optimizations()
  local config = require('port_config')
  if not config.native or config.optimizations == false then return end
  local native = B.get()
  if native.optimizations == false then return end
  return native
end
function B.beginFrame()
  if require('port_config').native then return B.get().begin_frame end
end
return B
