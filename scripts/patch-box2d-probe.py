"""Read existing Box2D phase counters after Step; enabled only by diagnostics."""
from pathlib import Path
root=Path(__file__).resolve().parent.parent
path=root/'.tools/lovepotion-src/source/objects/world/world.cpp'
data=path.read_text()
marker='// SNKRX PERF5: Box2D phase counters'
if marker not in data:
    anchor='    this->world->Step(delta, velocityIterations, positionIterations);'
    assert data.count(anchor)==1
    data=data.replace(anchor, anchor + '''
    // SNKRX PERF5: Box2D phase counters
    if (perf5_probe::enabled)
    {
        const auto& p = this->world->GetProfile();
        const double fields[] = {p.step, p.collide, p.solve, p.solveInit,
                                 p.solveVelocity, p.solvePosition, p.broadphase, p.solveTOI};
        for (int i=0; i<8; ++i) perf5_probe::phases[i] += fields[i];
    }
''')
    path.write_text(data)
print('Applied diagnostic Box2D phase counters.')
