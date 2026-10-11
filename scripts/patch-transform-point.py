"""Fix diagnostic point transforms: single_view copied the destination."""
from pathlib import Path
p = Path(__file__).resolve().parent.parent / '.tools/lovepotion-src/include/modules/graphics/graphics.tcc'
s = p.read_text(encoding='utf8')
anchor = 'TransformXY(std::views::single(result),\n                                                    std::views::single(point));'
inverse = 'TransformXY(std::views::single(result),\n                                                              std::views::single(point));'
if anchor in s:
    s = s.replace(anchor, 'TransformXY(std::span(&result, 1), std::span(&point, 1)); // SNKRX3DS: write into result')
    s = s.replace(inverse, 'TransformXY(std::span(&result, 1), std::span(&point, 1)); // SNKRX3DS: write into result')
    p.write_text(s, encoding='utf8')
print('Applied point-transform destination fix.')
