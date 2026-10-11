#pragma once
#include <3ds.h>
namespace perf5_probe {
inline bool enabled=false;
inline uint64_t wait=0,physics=0,callbacks=0,destroy=0;
inline uint64_t callbackCount=0,drawCalls=0,vertices=0;
inline double phases[8] = {};
inline double maxAngle=0,maxSpeed=0,maxMass=0;
inline uint64_t badBodies=0,maxContacts=0;
inline void reset() {
    wait=physics=callbacks=destroy=callbackCount=drawCalls=vertices=0;
    for (auto& value : phases) value=0;
    maxAngle=maxSpeed=maxMass=0; badBodies=maxContacts=0;
}
inline uint64_t tick() { return enabled ? svcGetSystemTick() : 0; }
}
