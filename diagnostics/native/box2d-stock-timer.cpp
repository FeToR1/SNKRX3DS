// Diagnostic clock for the installed, otherwise byte-identical Box2D objects.
// Its unsupported-platform b2Timer has no data members, so keep the ABI intact
// and store start ticks by the stack object's address instead.
#include <box2d/b2_timer.h>
#include <3ds.h>
#include <cstdint>
namespace {
struct Entry { const b2Timer* timer=nullptr; uint64_t start=0; };
Entry entries[512];
Entry& entry(const b2Timer* timer) {
    unsigned index=(uintptr_t(timer)>>2)&511;
    for(unsigned i=0;i<512;++i) {
        Entry& item=entries[(index+i)&511];
        if(item.timer==timer || !item.timer) { item.timer=timer; return item; }
    }
    // Exhaustion is a failed diagnostic, never an implicit timer replacement.
    svcBreak(USERBREAK_PANIC);
    return entries[0];
}
}
b2Timer::b2Timer() { Reset(); }
void b2Timer::Reset() { entry(this).start=svcGetSystemTick(); }
float b2Timer::GetMilliseconds() const {
    return float(1000.0*double(svcGetSystemTick()-entry(this).start)/SYSCLOCK_ARM11);
}
