"""Opt-in finite-value and range probes; no change to physics state."""
from pathlib import Path
root=Path(__file__).resolve().parent.parent
path=root/'.tools/lovepotion-src/source/objects/world/world.cpp'
data=path.read_text()
marker='// SNKRX PERF5: body health before Step'
if marker not in data:
    anchor='    const auto stepStarted = perf5_probe::tick();'
    assert data.count(anchor)==1
    data=data.replace(anchor,'''    // SNKRX PERF5: body health before Step
    if (perf5_probe::enabled)
    {
        perf5_probe::maxContacts = std::max(perf5_probe::maxContacts,
            uint64_t(this->world->GetContactCount()));
        for (auto* body=this->world->GetBodyList(); body; body=body->GetNext())
        {
            const auto p=body->GetPosition(), v=body->GetLinearVelocity();
            const double angle=body->GetAngle(), mass=body->GetMass();
            if (!std::isfinite(p.x) || !std::isfinite(p.y) || !std::isfinite(v.x) ||
                !std::isfinite(v.y) || !std::isfinite(angle) || !std::isfinite(mass))
                ++perf5_probe::badBodies;
            perf5_probe::maxAngle=std::max(perf5_probe::maxAngle,std::abs(angle));
            perf5_probe::maxSpeed=std::max(perf5_probe::maxSpeed,
                std::sqrt(double(v.x)*v.x+double(v.y)*v.y));
            perf5_probe::maxMass=std::max(perf5_probe::maxMass,mass);
        }
    }
'''+anchor)
    data='#include <cmath>\n'+data
    path.write_text(data)
print('Applied opt-in Box2D body health probe.')
