"""Fix the runtime's borrowed view of a destroyed local getState buffer.

The returned owning string lives through luax::PushString's full expression.
No seed, random stepping, floating-point arithmetic or hot update path changes.
"""
from pathlib import Path
root=Path(__file__).resolve().parent.parent/'.tools/lovepotion-src'
for relative,old,new in (
    ('include/objects/randomgenerator/randomgenerator.hpp','std::string_view GetState() const;','std::string GetState() const; // SNKRX PERF6: own serialized RNG state'),
    ('source/objects/randomgenerator/randomgenerator.cpp','std::string_view RandomGenerator::GetState() const','std::string RandomGenerator::GetState() const')):
    p=root/relative;s=p.read_text()
    if new not in s:
        assert s.count(old)==1,(relative,old)
        p.write_text(s.replace(old,new,1))
print('Applied owned RNG state serialization; generator stepping unchanged.')
