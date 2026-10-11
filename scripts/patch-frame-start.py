"""Optional early frame sync, before timer.step and simulation in the stock loop."""
from pathlib import Path
root=Path(__file__).resolve().parent.parent
runtime=root/'.tools/lovepotion-src'
path=runtime/'platform/ctr/source/utilities/driver/renderer/renderer_ext.cpp'
data=path.read_text()
if 'void snkrx_begin_frame()' not in data:
    data+='''
extern "C" void snkrx_begin_frame()
{
    love::Renderer<love::Console::CTR>::Instance().EnsureInFrame();
}
'''
    path.write_text(data)
path=runtime/'source/modules/love/scripts/callbacks.lua'
data=path.read_text()
marker='        -- SNKRX3DS: synchronize before calculating elapsed simulation time.'
if marker not in data:
    anchor='        if love.timer then\n            delta = love.timer.step()'
    assert data.count(anchor)==1
    data=data.replace(anchor,'''        -- SNKRX3DS: synchronize before calculating elapsed simulation time.
        if love._snkrxEarlyFrame and love.graphics and love.graphics.isActive() then
            love._snkrxEarlyFrame()
        end

'''+anchor)
    path.write_text(data)
print('Applied optional sync at the start of the stock game loop.')
