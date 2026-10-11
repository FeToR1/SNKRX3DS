"""Transfer the completed local draw commands instead of cloning their arrays.

Keep the lvalue overload for callers which retain commands. Only the audited
CTR call sites transfer ownership; other consoles retain their original API.
"""
from pathlib import Path
root=Path(__file__).resolve().parent.parent
runtime=root/'.tools/lovepotion-src'
header=runtime/'platform/ctr/include/utilities/driver/renderer_ext.hpp'
data=header.read_text()
if 'bool Render(DrawCommand&& command);' not in data:
    data=data.replace('bool Render(DrawCommand& command);','bool Render(DrawCommand& command);\n\n        bool Render(DrawCommand&& command);')
    header.write_text(data)
path=runtime/'platform/ctr/source/utilities/driver/renderer/renderer_ext.cpp'
data=path.read_text()
if 'bool Renderer<Console::CTR>::Render(DrawCommand&& command)' not in data:
    anchor='bool Renderer<Console::CTR>::Render(DrawCommand& command)\n{'
    assert data.count(anchor)==1
    data=data.replace(anchor,'''bool Renderer<Console::CTR>::Render(DrawCommand& command)
{
    return Render(command.Clone());
}

bool Renderer<Console::CTR>::Render(DrawCommand&& command)
{''')
    data=data.replace('m_commands.push_back(command.Clone());','m_commands.push_back(std::move(command));')
    path.write_text(data)
files={'source/objects/font/font.cpp':'drawCommand',
       'source/objects/textbatch/textbatch.cpp':'drawCommand',
       'source/objects/spritebatch/spritebatch.cpp':'command',
       'source/objects/mesh/mesh.cpp':'command',
       'source/utilities/driver/renderer/polyline/polyline.cpp':'command',
       'include/modules/graphics/graphics.tcc':'command'}
for file,var in files.items():
    path=runtime/file; data=path.read_text()
    old=f'Renderer<Console::Which>::Instance().Render({var});'
    new=f'''#if defined(__3DS__)
            Renderer<Console::Which>::Instance().Render(std::move({var}));
#else
            {old}
#endif'''
    if f'Render(std::move({var}))' not in data:
        assert old in data,file
        # Preserve the mesh's single conditional statement when adding #if.
        data=data.replace(old,new)
        path.write_text(data)
path=runtime/'platform/ctr/source/objects/texture_ext.cpp'
data=path.read_text()
if '#if SNKRX_OPTIMIZATIONS' not in data:
    changed=data.replace('Instance().Render(command);','Instance().Render(std::move(command));')
    if changed != data: path.write_text(changed)
print('Applied ownership transfer at audited CTR command call sites.')
