"""Merge only adjacent, state-identical independent triangles on CTR.

Keep the vertex bytes and their order. Fans and strips remain separate draws.
The patch is pinned to the runtime layout checked by build-native.ps1.
"""
from pathlib import Path

root = Path(__file__).resolve().parent.parent
path = root / '.tools/lovepotion-src/platform/ctr/source/utilities/driver/renderer/renderer_ext.cpp'
data = path.read_text()
marker = '// SNKRX PERF5: adjacent independent triangle batches'
if marker not in data:
    begin = data.index('    for (const auto& command : m_commands)')
    end = data.index('\n    m_commands.clear();', begin)
    data = data[:begin] + '''    // SNKRX PERF5: adjacent independent triangle batches
    for (size_t index = 0; index < m_commands.size();)
    {
        const auto& first = m_commands[index];
        size_t end = index + 1;
        if (first.type == PRIMITIVE_TRIANGLES && first.count % 3 == 0)
        {
            while (end < m_commands.size())
            {
                const auto& next = m_commands[end];
                if (next.type != first.type || next.count % 3 != 0 ||
                    next.format != first.format || next.shader != first.shader ||
                    next.handles != first.handles)
                    break;
                ++end;
            }
        }

        const size_t start = m_vertexOffset;
        for (size_t i = index; i < end; ++i)
        {
            const auto& command = m_commands[i];
            std::memcpy(m_vertices + m_vertexOffset, command.Vertices().get(), command.size);
            m_vertexOffset += command.count;
        }
        SetTexEnvFunction(first.format);
        if (!s_primitive || s_primitiveType != first.type)
        {
            if (!(s_primitive = primitiveModes.Find(first.type)))
                throw love::Exception("Invalid primitive mode");
            s_primitiveType = first.type;
        }
        ++drawCallsBatched;
        if (perf5_probe::enabled)
        {
            ++perf5_probe::drawCalls;
            perf5_probe::vertices += m_vertexOffset - start;
        }
        C3D_DrawArrays(*s_primitive, start, m_vertexOffset - start);
        index = end;
    }
''' + data[end:]
    path.write_text(data)
print('Applied order-preserving CTR triangle batching.')
