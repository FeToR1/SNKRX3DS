# PERF6: owned particle state and native graphics preparation

PERF6 retains the LuaJIT **interpreter**, disabled JIT/FFI, finite steering, Box2D, refresh-aware pacing and the complete fixed-step accumulator from PERF5. It adds persistent native particle state and equivalent native graphics preparation. These improve the measured fights, but **stable 60 FPS in heavy combat is still not established**. All new timing results below come from Azahar, not physical hardware.

The user reports approximately 60 FPS below roughly 30 enemies and 45 FPS in larger packs on their physical New 3DS with **PERF5**. That informal observation is preserved separately in [the hardware note](perf6/hardware-user-note.md). It is not a PERF6 test or an emulator calibration.

## Accepted implementation

### Persistent native objects and common clocks

[The native pool](../native/perf6.hpp) owns each eligible `HitParticle`'s position, angle, dimensions, speed, initial tween values, lifetime and three common clocks across simulation steps. Consecutive eligible objects update through a single Lua/C call. The native step performs the original cubic tween, movement, timer advancement and strict `age > duration` expiry, in the original order. This removes the particle's otherwise mostly empty Trigger, Springs, Flashes, HitFX and Spring tables, their repeated method calls and the Lua tween closure.

This is owned state, rather than a per-frame mirror or a tiny arithmetic helper. A small Lua proxy remains in the original group/class/id lists, retaining parent, color, identity and other public state. Creation consumes the original RNG draws in their original order, including UID and tween tag. The group timer, dynamic additions, custom object updates, forced update timing, Box2D, pre-cleanup spatial snapshot and reverse cleanup retain their semantics.

[The Lua adapter](../port/perf6.lua) materializes the full original components when code accesses a component, changes numeric state, overrides the update method, transfers/re-adds an object or invokes its update directly. Remaining tween time, initial values and clocks are preserved; this fallback consumes no new gameplay randomness. External references remain readable after expiry, slot reuse and group destruction. Groups with a physics world and constructors with unsupported extra fields retain original initialization.

The pool uses a contiguous vector and recycles released slots. A native record has 13 doubles and an active flag, approximately 112 bytes with target alignment, plus free indices/vector capacity. Allocation follows the maximum concurrent population; it does not allocate a fresh pool every step. There is no registry root, worker thread or sampling thread. Lua heap readings do **not** include this native storage.

### Native graphics preparation

Native calls prepare filled rectangles and complete runs of particles, preserving rounded geometry, transforms, parent hit flash, hidden state, color restoration, ordering and camera attachment. The combined mode draws owned particle data directly, eliminating the CPU-only prototype's per-particle getter during Lua rendering.

Supported tagged text compiles glyph references into a retained native packet. Each frame uses the live per-character position, rotation, scale and origin. Known original palette callbacks use the same colors; unknown/custom callbacks fall back to original Lua drawing. Before any packet emits vertices, it validates every character and draw callback; in-place string changes or callback changes rebuild/fall back without partially drawing twice. Both `blue2` and `yellow2` palettes are resolved independently rather than interpreted as shades of the base color.

[The CTR backend patch](../scripts/patch-perf6-fans.py) expands eligible primitive triangle fans directly into the existing linear GPU vertex buffer, preserving the exact `(0,j,j+1)` triangle sequence and every vertex attribute. Adjacent compatible independent triangles merge through the existing renderer; texture/shader/format/state barriers remain. Expansion is enabled only around the new rectangle/particle calls. Circles, unrelated fans and unsupported geometry retain their original paths.

This uses the existing LÖVEPotion/Citro3D graphics context and shader path. A separate Citro2D context was not adopted: switching rendering state between two contexts would add synchronization and make image equivalence harder to maintain. No replacement sprites or square particles are used to inflate the comparison.

The tradeoff is more vertex traffic and a larger fixed linear GPU buffer: `6 * MAX_OBJECTS` becomes `18 * MAX_OBJECTS`, approximately 0.844 → 2.531 MiB, **+1.688 MiB**. The 256-particle fixture emits 21,780 instead of 8,468 vertices. Every independent variant uses this same rebuilt backend/buffer; flags isolate preparation rather than changing its allocation. The original renderer's capacity remains bounded; this is not a claim that arbitrarily large scenes fit.

### Runtime correctness repair

Repeated paired construction tests exposed a separate existing bug in LÖVEPotion: `RandomGenerator::GetState()` returned a `std::string_view` into a local stack buffer. The buffer was already dead when the Lua binding copied it. [The repair](../scripts/patch-rng-state.py) returns an owning `std::string`, with the same hexadecimal bytes, seed algorithm and random draw sequence. Five hundred state-save/restore/next-draw tests now pass in every prototype mode.

The initial independent architecture series used runtime `d791611f…`; the repair is in final runtime `e8709a05…`. `GetState()` is not called in the timed architecture loop. Nevertheless, the combined candidate was compared again against disabled PERF6 on the **same final runtime**; the two revisions are kept in separate tables. Ordinary PERF5/PERF6 comparisons use the frozen original PERF5 runtime against the final runtime.

## Experimental method and results

The complete tables, repetition ranges and object counts are in [measured results](perf6/results.md). Machine-readable data are [independent medians](perf6/medians.json), [final same-runtime medians](perf6/final-matched-medians.json), [mass-particle medians](perf6/mass-medians.json), [stock combat medians](perf6/stock-medians.json) and [Legacy medians](perf6/legacy-medians.json). Each case folder retains its manifest, exact injected Lua and raw trace or framebuffer.

All accepted timings use the same host, Azahar 2126.2, New 3DS mode, **100% CPU**, frame limit **100%**, resolution **1**, no simultaneous emulator jobs and seed **327**. Settings/runtime/game/payload hashes are recorded per run; [environment](perf6/environment.json) and [source provenance](perf6/source-provenance.json) identify the toolchain and runtime patches. PERF5's warnings about incompletely emulated New 3DS CPU/cache configuration still apply: 100% emulation is not a physical CPU calibration. Draw timings measure the draw/prepare phase before presentation, including Lua/native command preparation and any waits inside that phase; they are not standalone GPU execution times.

### Measure each change before combining

Four independent variants (`none`, `objects`, `graphics`, `batch`) ran three times at both 16 and 32 enemies. Their order rotates by repetition. Each completes exactly **600 simulation steps = 10 simulated seconds**, with four level-one classic heroes, real attacks/AI/physics and the diagnostic real-time policy. All simulation debt is retained. This series establishes the standalone effect before the combined variant is accepted.

- Owned particles alone reduce whole-fight update cost by approximately **2.8% at 16** and **2.4% at 32** enemies. Their older Lua draw path needs an extra native getter; draw cost rises, limiting FPS improvement.
- Native graphics alone lowers drawing preparation by about **5% at 16** and **4% at 32** enemies. Adding equivalent fan preparation lowers it by about **8% and 9%**, respectively. Update cost is essentially unchanged within run variation.
- On the same final runtime, the combined variant changes 16-enemy diagnostic FPS **40.09 → 44.06**, update **9.874 → 9.561 ms/step**, draw **8.783 → 8.249 ms/present**. At 32 enemies: FPS **9.22 → 9.60**, update **17.733 → 17.130**, draw **11.163 → 10.072**. These are three-run medians, not stable-frame guarantees. Both host and guest intervals are saved; the independent host check does not support any hidden 300% clock result.

### Equivalent-work mass effect test

The isolated fixture retains **256 live original HitParticles**, exactly 240 steps/presentations and four simulated seconds, measuring after 60 warmup steps. All variants have identical final state checksum and byte-identical frames on both screens. Counters are enabled equally. This is a one-step diagnostic, not ordinary gameplay FPS.

Owned state cuts the isolated particle update from approximately **8.53 to 3.88 ms**. Without native graphics, drawing increases from **26.77 to 30.70 ms** and diagnostic FPS barely changes. Native fan preparation independently reduces drawing to about **21.57 ms** and GPU calls **548 → 38**, at the vertex-bandwidth/memory cost described above. The combined three-run median is **3.906 ms update, 21.316 ms draw and 37.50 diagnostic FPS**, compared with **27.20** for the control, approximately **+38%**. This demonstrates why reducing table/method overhead matters, and why optimizing only the update side is insufficient.

### Ordinary gameplay on levels 1–3

The stock-loop fixtures purchase four actual heroes through the shop, preserve the production `love.run`, exercise the original AI/contact/projectile/ability paths and protect HP/replenish enemies only in the separate benchmark identity. They do not change production HP, spawning, attacks or damage. Stage 1 uses archer/scout/engineer/swordsman L1, stage 2 vagrant/swordsman/archer/scout L1, and stage 3 wizard/archer/scout/cannoneer L3, including projectile and area attacks.

Each PERF5/PERF6 pair measures **600–605 simulation steps**, 10–10.083 simulated seconds; the unchanged loop can finish a frame up to five steps beyond the threshold. Two repetitions reverse variant order. Seed 327 is reset before purchases and arena creation. The final results are:

| Stage | Enemies | PERF5 FPS median | PERF6 FPS median | Update ms/step PERF5 → PERF6 |
|---|---:|---:|---:|---:|
| 1 | 16 | 44.05 | 46.85 | 9.130 → 9.008 |
| 1 | 32 | 9.66 | 10.64 | 16.819 → 16.017 |
| 2 | 16 | 52.14 | 54.62 | 9.183 → 9.025 |
| 2 | 32 | 10.53 | 11.44 | 16.500 → 16.145 |
| 3 | 16 | 38.93 | 44.28 | 11.045 → 10.527 |
| 3 | 32 | 8.98 | 9.67 | 19.500 → 18.388 |

Actual object/effect/projectile counts and FPS ranges accompany the raw traces. At stage 3 / 16, PERF6's two runs span **41.29–47.26 FPS** and PERF5's **37.36–40.50**; a two-run median is weak evidence for an exact percentage. At 32, update exceeds or approaches the entire 16.67 ms step budget before drawing, and catch-up debt still grows. The fixture records this slowdown; the implementation does not discard elapsed time to conceal it.

Equal seed and duration do not guarantee identical trajectories: wall-clock tags/animations and presentation grouping can alter RNG consumption and enemy replenishment timing. In addition, LuaJIT independently randomizes string hashing, so original `pairs(triggers)` callback order can differ across processes even with a virtual clock. Two disabled-PERF6 controls already differ on the first measured frame; [the audit](perf6/cross-process-randomness.json) retains both traces. A separate one-step virtual-clock equivalence fixture canonicalizes trigger traversal equally in all variants before comparing per-step enemy/object/time traces. This fixture changes test-only callback ordering; its FPS is **excluded** from gameplay claims, and production callback traversal remains unchanged.

Initial ordinary-loop trials measured the same number of **displayed frames** instead of steps. That exposed the slower variant to more simulated combat and distorted the comparison. Those exploratory results are retained in `perf6/frame-count-stock/` and are excluded from accepted tables. The earlier interrupted native snapshot prototype omitted deferred-cell metadata reset; it was fixed, correctness tests expanded and the independent series restarted. Its traces remain in `perf6/pre-snapshot-fix/`, also excluded. `probe-*` folders are initial exploratory runs, not accepted results.

## Validation, remaining bottlenecks and delivery

All existing PERF5 tests remain available. Added paired fixtures cover constructor randomness, 160 varied particle lifetimes, exact cubic values/clocks/expiry, forced/zero/variable dt, deferred spatial cells, component mutation, transfer/re-add, slot reuse, retained expired references, group destruction and custom instance/class methods. They also cover rotated/alpha/hidden/parent-flash particles, interleaved draw order, nonuniform transforms, palette-tag text, character mutation and user draw callbacks. [All six mode captures match](perf6/pixel-equivalence.json); [the mass fixtures match](perf6/mass-equivalence.json).

The accepted production archives are checked separately by the original native, render and New/Legacy integration suites and ordinary startup tests. Source/build parity verifies the unmodified upstream main, 50 unchanged modules, four expected prior patches, both UI configurations, licenses, hardware/emulator payload equivalence, SD ZIP contents and absence of injected test code. [Final release validation and long-run results](perf6/release-validation.md) links those checks; raw results are retained under `perf6/release-*`.

The longer stock-loop level-3 projectile fight completes **6,000 steps / 100 simulated seconds in 99.997 guest seconds**, averaging **33.59 FPS**, **11.915 ms/step** and **5.200 ms draw/present**. The original spawning raises the actual population from the target 16 to as many as 20 enemies; effects peak at 273, total objects at 307 and projectiles at six. End/max simulation debt is **11.33/309.23 ms**. The Lua heap starts/ends/peaks at **6.08/4.74/9.63 MiB**. The complete fixture creates 12,183 native particles and materializes 57, including menu/warmup work. This confirms sustained progress and slot reuse across many lifetimes, not a permanent memory plateau or a stable per-frame FPS claim.

The final bottleneck remains the Lua enemy/player/common-object/timer/steering workload and numerous gameplay callbacks. Owned particles accelerate a small subset in ordinary combat; they do not remove each enemy's original update or its ability logic. Instrumented coarse scopes and native physics probes are kept separate from release FPS in [the profile case](perf6/profile-both-batch-32/manifest.json). Their exclusive scope costs locate the remaining work; they are not an estimate of the uninstrumented frame budget. Native Box2D/callback measurements are nested and must not be added twice.

In that 600-step instrumented run, exclusive enemy work is **3.456 ms/step**, remaining common-object work **3.246**, separation **2.494**, steering **1.547**, timers **1.184**, stats **1.045** and wander **0.644**. Whole update is **20.625 ms/step** with instrumentation, native physics **1.157** and binding callbacks **0.518** (nested). Zero non-finite bodies are recorded. This locates the next constraint beyond the already accelerated effect pool; GPU batching alone cannot recover the 60-step/s CPU budget at 32 enemies.

The results justify accepting owned effects plus native preparation, but do not justify rewriting every enemy/ability or replacing Box2D without new paired behavior fixtures. Generic callback timers still require original Lua callback ordering and ownership; particle-local clocks were the safe first native subset. Further work should target persistent enemy/common component state and bulk timer scheduling with explicit fallback for callback effects, rather than more scalar math helpers. The new per-character preflight, proxy/public-field fallback and geometry bandwidth are also residual costs. No enemy, ability, particle or simulation step is skipped to improve these numbers.

Production defaults select `BothBatch` when `-Original -Native` uses a PERF6-capable runtime; `-Perf6 Off|Objects|Graphics|Batch|Both|BothBatch` reproduces independent variants. `Off` is a final-runtime control, not an exact frozen PERF5 executable. Older official/non-native builds automatically leave PERF6 disabled.

Builds: `dist/snkrx3ds-game.3dsx` (New), `dist/snkrx3ds-game-legacy.3dsx`, matching `-azahar.3dsx`, `.love` and `-sd.zip`. The explicit `snkrx3ds-perf6-debug` build uses the familiar Legacy/debug interface. [Release artifact hashes and sizes](perf6/release-artifacts.json) identify the final outputs. SD ZIPs contain only one application file inside `3ds/<name>/`; no console firmware, boot file or system directory is modified. PERF6 has not been copied onto the physical SD or measured on hardware during this stage.

Reproduce from the project root after installing the dependencies documented for PERF5:

```powershell
scripts/build-luajit.ps1
scripts/build-native.ps1
scripts/build-lua.ps1 -Original -Native -UI New
scripts/build-lua.ps1 -Original -Native -UI New -Azahar
scripts/build-lua.ps1 -Original -Native -UI Legacy -OutputName snkrx3ds-game-legacy
scripts/build-lua.ps1 -Original -Native -UI Legacy -OutputName snkrx3ds-game-legacy -Azahar
python scripts/verify-game-build.py
```

The serial PERF6 runners are `make-perf6.py`, `run-perf6-check.py`, `run-perf6-mass.py`, `run-perf6-series.py`, `run-perf6-validation.py`, `verify-perf6-evidence.py` and `summarize-perf6.py`. Their architecture comparisons require the frozen PERF5 archives/runtime recorded in the manifests; do not replace those control files with a newly optimized game. Emulator jobs must run sequentially. Existing PERF5 runner defaults continue writing to `docs/perf5`; PERF6 passes its own output root explicitly.
