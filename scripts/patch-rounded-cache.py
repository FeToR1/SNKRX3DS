"""Bounded cache of the runtime's exact rounded-rectangle trig values."""
from pathlib import Path
root = Path(__file__).resolve().parent.parent
path = root / '.tools/lovepotion-src/include/modules/graphics/graphics.tcc'
text = path.read_text(encoding='utf8')
marker = '// SNKRX3DS: cache exact corner trig; bounded to 65 segment counts.'
if marker not in text:
    start = text.index('        void Rectangle(DrawMode mode, float x, float y, float width, float height, float rx,')
    end = text.index('        void Rectangle(', start + 20)
    block = text[start:end]
    anchor = '            Vector2 coords[pointCount + 1] {};'
    assert block.count(anchor) == 1
    cache = '''            // SNKRX3DS: cache exact corner trig; bounded to 65 segment counts.
            static std::array<std::vector<Vector2>, 65> cornerTrig;
            const std::vector<Vector2>* cached = nullptr;
            if (points <= 64)
            {
                auto& values = cornerTrig[points];
                if (values.empty())
                {
                    values.resize(pointCount + 1);
                    for (int quadrant = 0; quadrant < 4; ++quadrant)
                    {
                        float angle = quadrant * halfPi;
                        for (int index = quadrant * (points + 2);
                             index <= (quadrant + 1) * (points + 2);
                             ++index, angle += angleShift)
                            values[index] = Vector2(cosf(angle), sinf(angle));
                    }
                }
                cached = &values;
            }
'''
    # Later quadrants overwrite shared endpoint entries just as the original
    # loops overwrite coords there. Only the final coordinates are submitted.
    block = block.replace('cosf(phi)', '(cached ? (*cached)[index].x : cosf(phi))')
    block = block.replace('sinf(phi)', '(cached ? (*cached)[index].y : sinf(phi))')
    block = block.replace(anchor, cache + anchor)
    text = text[:start] + block + text[end:]
    path.write_text(text, encoding='utf8')
print('Applied bounded rounded-corner trig cache.')
