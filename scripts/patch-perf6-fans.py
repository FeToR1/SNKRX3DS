"""Opt-in native fan preparation. Keep triangle order and renderer barriers.

Expansion happens into the existing linear GPU buffer, without another heap
allocation. Decline expansion when it would exceed that buffer's capacity.
"""
from pathlib import Path
root=Path(__file__).resolve().parent.parent
base=root/'.tools/lovepotion-src'
def edit(relative,old,new,marker):
    p=base/relative;s=p.read_text()
    if marker not in s:
        assert s.count(old)==1,(relative,old)
        p.write_text(s.replace(old,new,1))
edit('include/utilities/driver/renderer/drawcommand.tcc',
     '        std::unique_ptr<Vector2[]> positions;',
     '        // SNKRX PERF6: native preparation flag\n        bool perf6Fan = false;\n        std::unique_ptr<Vector2[]> positions;',
     '// SNKRX PERF6: native preparation flag')
edit('platform/ctr/include/utilities/driver/renderer_ext.hpp',
     '        static void FlushVertices();',
     '        // SNKRX PERF6: scoped fan preparation\n        static inline bool perf6FanBatch = false;\n        static inline size_t perf6QueuedVertices = 0;\n        static void FlushVertices();',
     '// SNKRX PERF6: scoped fan preparation')
edit('platform/ctr/include/utilities/driver/renderer_ext.hpp',
     'VERTEX_BUFFER_SIZE = 6 * MAX_OBJECTS;',
     'VERTEX_BUFFER_SIZE = 18 * MAX_OBJECTS; // SNKRX PERF6: worst-case fan expansion',
     '// SNKRX PERF6: worst-case fan expansion')
relative='platform/ctr/source/utilities/driver/renderer/renderer_ext.cpp'
p=base/relative;s=p.read_text()
if '// SNKRX PERF6: reserve expansion within the GPU buffer' not in s:
    anchor='    Shader<Console::CTR>::defaults[command.shader]->Attach();'
    assert s.count(anchor)==1
    s=s.replace(anchor,'''    // SNKRX PERF6: reserve expansion within the GPU buffer
    const size_t expanded = command.count >= 3 ? (command.count - 2) * 3 : 0;
    command.perf6Fan = perf6FanBatch && command.type == PRIMITIVE_TRIANGLE_FAN &&
        command.format == CommonFormat::PRIMITIVE && command.count >= 3 &&
        m_vertexOffset + perf6QueuedVertices + expanded <= VERTEX_BUFFER_SIZE;
    const size_t preparedCount = command.perf6Fan ? expanded : command.count;
''' + anchor,1)
    # A texture/shader barrier may flush first; reserve only at enqueue.
    anchor='        m_commands.push_back(std::move(command));'
    assert s.count(anchor)==2
    s=s.replace(anchor,'        perf6QueuedVertices += preparedCount;\n'+anchor)
    s=s.replace('        if (first.type == PRIMITIVE_TRIANGLES && first.count % 3 == 0)',
        '        const auto preparedType = first.perf6Fan ? PRIMITIVE_TRIANGLES : first.type;\n        if (preparedType == PRIMITIVE_TRIANGLES && (first.perf6Fan || first.count % 3 == 0))',1)
    s=s.replace('                if (next.type != first.type || next.count % 3 != 0 ||',
        '                const auto nextType = next.perf6Fan ? PRIMITIVE_TRIANGLES : next.type;\n                if (nextType != preparedType || (!next.perf6Fan && next.count % 3 != 0) ||',1)
    anchor='''            std::memcpy(m_vertices + m_vertexOffset, command.Vertices().get(), command.size);
            m_vertexOffset += command.count;'''
    assert s.count(anchor)==1
    s=s.replace(anchor,'''            if (command.perf6Fan)
            {
                const auto* vertices = command.Vertices().get();
                for (size_t j = 1; j + 1 < command.count; ++j)
                {
                    m_vertices[m_vertexOffset++] = vertices[0];
                    m_vertices[m_vertexOffset++] = vertices[j];
                    m_vertices[m_vertexOffset++] = vertices[j+1];
                }
            }
            else
            {
                std::memcpy(m_vertices + m_vertexOffset, command.Vertices().get(), command.size);
                m_vertexOffset += command.count;
            }''',1)
    s=s.replace('s_primitiveType != first.type','s_primitiveType != preparedType',1)
    s=s.replace('primitiveModes.Find(first.type)','primitiveModes.Find(preparedType)',1)
    s=s.replace('s_primitiveType = first.type','s_primitiveType = preparedType',1)
    s=s.replace('    m_commands.clear();','    m_commands.clear();\n    perf6QueuedVertices = 0;',1)
    p.write_text(s)
print('Applied opt-in fan preparation into the existing GPU buffer.')
