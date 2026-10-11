"""Opt-in native probes distinguish CPU, graphics waits and Lua contacts."""
from pathlib import Path
root=Path(__file__).resolve().parent.parent
runtime=root/'.tools/lovepotion-src'
cmake=runtime/'CMakeLists.txt'
data=cmake.read_text()
line='\ntarget_include_directories(lovepotion PRIVATE "../../native")\n'
if line not in data: cmake.write_text(data+line)
files={
    'platform/ctr/source/utilities/driver/renderer/renderer_ext.cpp':[
        ('        C3D_FrameBegin(C3D_FRAME_SYNCDRAW);','        const auto probeStarted = perf5_probe::tick();\n        C3D_FrameBegin(C3D_FRAME_SYNCDRAW);\n        if(perf5_probe::enabled) perf5_probe::wait += perf5_probe::tick()-probeStarted;'),
        ('        ++drawCallsBatched;','        ++drawCallsBatched;\n        if(perf5_probe::enabled) { ++perf5_probe::drawCalls; perf5_probe::vertices += command.count; }')],
    'source/objects/world/world.cpp':[
        ('        lua_call(this->state, args, 0);','        const auto callbackStarted = perf5_probe::tick();\n        lua_call(this->state, args, 0);\n        if(perf5_probe::enabled) { ++perf5_probe::callbackCount; perf5_probe::callbacks += perf5_probe::tick()-callbackStarted; }'),
        ('    this->world->Step(delta, velocityIterations, positionIterations);','    const auto stepStarted = perf5_probe::tick();\n    this->world->Step(delta, velocityIterations, positionIterations);\n    const auto stepEnded = perf5_probe::tick();\n    if(perf5_probe::enabled) perf5_probe::physics += stepEnded-stepStarted;'),
        ('    if (this->destructWorld)\n        this->Destroy();','    if (this->destructWorld)\n        this->Destroy();\n    if(perf5_probe::enabled) perf5_probe::destroy += perf5_probe::tick()-stepEnded;')]
}
for relative,patches in files.items():
    path=runtime/relative; data=path.read_text()
    if '#include <perf5_probe.hpp>' in data: continue
    for original,replacement in patches:
        assert data.count(original)==1,(relative,original)
        data=data.replace(original,replacement)
    path.write_text('#include <perf5_probe.hpp>\n'+data)
print('Applied opt-in native frame and contact probes.')
