"""Diagnostic-only clock for upstream Box2D 2.4.1's existing phase profiler."""
from pathlib import Path
root = Path(__file__).resolve().parent.parent
source = root / '.tools/box2d-src'
header = source / 'include/box2d/b2_timer.h'
data = header.read_text()
if '#elif defined(__3DS__)' not in data:
    data = data.replace('#elif defined(__linux__)', '#elif defined(__3DS__)\n\tunsigned long long m_start;\n#elif defined(__linux__)')
    header.write_text(data)
impl = source / 'src/common/b2_timer.cpp'
data = impl.read_text()
if '#elif defined(__3DS__)' not in data:
    data = data.replace('#elif defined(__linux__)', '''#elif defined(__3DS__)
#include <3ds.h>
b2Timer::b2Timer() { Reset(); }
void b2Timer::Reset() { m_start = svcGetSystemTick(); }
float b2Timer::GetMilliseconds() const {
    return float(1000.0 * double(svcGetSystemTick() - m_start) / SYSCLOCK_ARM11);
}
#elif defined(__linux__)''')
    impl.write_text(data)
print('Applied diagnostic timer; no solver changes.')
