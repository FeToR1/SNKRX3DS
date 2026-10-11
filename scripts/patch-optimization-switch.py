"""Compile-time switch for native acceleration, preserving correctness fixes."""
from pathlib import Path
import re

root = Path(__file__).resolve().parent.parent
base = root / '.tools/lovepotion-src'

def change(relative, old, new):
    path = base / relative
    text = path.read_text(encoding='utf-8')
    if new in text:
        return
    assert old in text, (relative, old)
    path.write_text(text.replace(old, new), encoding='utf-8')

change('include/modules/graphics/graphics.tcc', 'if (points <= 64)',
       'if (SNKRX_OPTIMIZATIONS && points <= 64)')
renderer = 'platform/ctr/source/utilities/driver/renderer/renderer_ext.cpp'
change(renderer, 'if (preparedType == PRIMITIVE_TRIANGLES &&',
       'if (SNKRX_OPTIMIZATIONS && preparedType == PRIMITIVE_TRIANGLES &&')
change(renderer, 'command.perf6Fan = perf6FanBatch &&',
       'command.perf6Fan = SNKRX_OPTIMIZATIONS && perf6FanBatch &&')
for relative in ('source/objects/font/font.cpp', 'source/objects/textbatch/textbatch.cpp',
                 'source/objects/spritebatch/spritebatch.cpp', 'source/objects/mesh/mesh.cpp',
                 'source/utilities/driver/renderer/polyline/polyline.cpp',
                 'include/modules/graphics/graphics.tcc'):
    path = base / relative
    text = path.read_text(encoding='utf-8')
    # Gate only the audited ownership-transfer calls. Other platform branches
    # (e.g. CTR texture handles in Mesh) are required in both configurations.
    changed = text.replace('#if defined(__3DS__) && SNKRX_OPTIMIZATIONS', '#if defined(__3DS__)')
    pattern = r'#if defined\(__3DS__\)(?=\n\s*Renderer<Console::Which>::Instance\(\)\.Render\(std::move\()'
    changed, count = re.subn(pattern, '#if defined(__3DS__) && SNKRX_OPTIMIZATIONS', changed)
    assert count > 0, relative
    if changed != text:
        path.write_text(changed, encoding='utf-8')
texture = base / 'platform/ctr/source/objects/texture_ext.cpp'
text = texture.read_text(encoding='utf-8')
canonical = '''    #if SNKRX_OPTIMIZATIONS
    Renderer<Console::CTR>::Instance().Render(std::move(command));
#else
    Renderer<Console::CTR>::Instance().Render(command);
#endif'''
if '    #if SNKRX_OPTIMIZATIONS' in text:
    start = text.index('    #if SNKRX_OPTIMIZATIONS')
    end = text.index('\n}', start)
    allowed = {line.strip() for line in canonical.splitlines()}
    assert all(line.strip() in allowed for line in text[start:end].splitlines())
    changed = text[:start] + canonical + text[end:]
else:
    original = '    Renderer<Console::CTR>::Instance().Render(std::move(command));'
    assert text.count(original) == 1
    changed = text.replace(original, canonical, 1)
if changed != text:
    texture.write_text(changed, encoding='utf-8')
print('Applied build-time native optimization switch.')
