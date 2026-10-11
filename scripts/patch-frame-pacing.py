"""Avoid waiting for a second refresh when the previous refresh already passed.

Keep Citro3D's blocking command-queue safety and cap on-screen submission to
the two actual display counters. This does not discard simulation time.
"""
from pathlib import Path
root=Path(__file__).resolve().parent.parent
path=root/'.tools/lovepotion-src/platform/ctr/source/utilities/driver/renderer/renderer_ext.cpp'
data=path.read_text()
marker='// SNKRX PERF5: reuse an elapsed display refresh'
if marker not in data:
    anchor='        C3D_FrameBegin(C3D_FRAME_SYNCDRAW);'
    assert data.count(anchor)==1
    data=data.replace(anchor,'''        // SNKRX PERF5: reuse an elapsed display refresh
        static bool initialized = false;
        static u32 previous[2] = {};
        const bool elapsed = initialized &&
            C3D_FrameCounter(0) != previous[0] && C3D_FrameCounter(1) != previous[1];
        C3D_FrameBegin(elapsed ? 0 : C3D_FRAME_SYNCDRAW);
        previous[0] = C3D_FrameCounter(0);
        previous[1] = C3D_FrameCounter(1);
        initialized = true;''')
    path.write_text(data)
print('Applied refresh-aware frame pacing; GPU queue waits retained.')
