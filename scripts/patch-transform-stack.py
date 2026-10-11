"""Balance the delegated TempTransform constructor used by text/images."""
from pathlib import Path
p = Path(__file__).resolve().parent.parent / '.tools/lovepotion-src/include/utilities/temptransform.hpp'
s = p.read_text(encoding='utf8')
old = '''            TempTransform(graphics)
        {
            this->graphics->PushTransform();
            this->graphics->InternalScale(transform);'''
new = '''            TempTransform(graphics)
        {
            // SNKRX3DS: the delegated constructor already pushed once.
            this->graphics->InternalScale(transform);'''
if old in s:
    s = s.replace(old, new)
    p.write_text(s, encoding='utf8')
else: assert 'SNKRX3DS: the delegated constructor already pushed once.' in s
print('Applied balanced text/image transform stack fix.')
