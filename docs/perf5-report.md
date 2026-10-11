# PERF5: interpreter cost, frame pacing and finite steering

This stage preserves upstream SNKRX gameplay, Box2D, both interfaces and the fixed 1/60-second simulation. It substantially improves 8–16-enemy scenes in Azahar. **Stable 60 FPS in heavy combat is not achieved.** A physical New 3DS measurement remains necessary.

## What changed in the release

- Lua 5.1 is replaced by the pinned LuaJIT **interpreter**, with JIT and FFI disabled, ARMv6k hard-float and the system allocator. This is not runtime machine-code generation. CTR PS supplies the VM hash seed independently of the game's RNG.
- LuaJIT uses optimized Lua table arithmetic for steering. Small native routines which repeatedly access Lua fields are slower on this VM; native UID generation remains enabled.
- Zero-length separation and vector truncation retain a finite zero vector. Previously, two exactly overlapping enemies produced NaNs, corrupting Box2D and causing approximately 310 ms continuous-collision stalls. The fix does not introduce random separation or change finite nonzero calculations.
- Temporary GPU vertex arrays transfer ownership to the command queue. Callers that retain their arrays still copy them. Compatible adjacent independent triangle lists batch together without changing order or state.
- GPU synchronization stays blocking. Frame pacing avoids an additional VBlank after an already late frame; early synchronization feeds the complete elapsed time to the fixed-step accumulator. No elapsed time is discarded and no simulation speed is reduced.
- Full LuaJIT copyright/license accompanies the fused game archive.

Native particle and dense-enemy-mirror prototypes are **excluded** from release builds. The statistical profiler is also a separate executable/library and creates no sampling thread in the release.

The final default artifacts are `dist/snkrx3ds-game.3dsx` (New), `dist/snkrx3ds-game-legacy.3dsx`, their `-azahar.3dsx` counterparts and SD ZIPs. Their runtime and every archive entry are identical to the tested PERF5 candidates; only ZIP timestamps differ. [Final artifact hashes and sizes](perf5/release-artifacts.json). The New executable is **3,876,440 bytes** (3.70 MiB).

## Measurement and emulator audit

All accepted runs use New 3DS mode, CPU clock **100%**, frame limit **100%**, native resolution **1**, and the same host. Runners check these settings and save their hash. Guest clock is `svcGetSystemTick`; independent host clock is Azahar's `svcGetSystemInfo(0x20000, 1)` diagnostic extension. CSVs contain both intervals. Host and guest FPS agree closely in the completed runs; no 300% CPU results support the release claims.

Azahar logs `ConfigureNew3DSCPU` as unimplemented, including the request for fast New 3DS CPU/cache mode. A New 3DS checkbox and 100% clock therefore do **not** establish equivalence with physical hardware. This is a remaining explanation for the earlier emulator/device discrepancy, not a measured calibration. The hardware FPS below is unknown.

PERF4's quoted 51.85 ms update was **per displayed frame**, with approximately 4.53 simulation steps. It was approximately 11.45 ms per step. Comparing 51.85 with a new single-step timing would exaggerate the speedup. Present/clear/native C time can include GPU waits; it is not all useful rendering work.

The diagnostic real-time policy retains the full accumulator, executes up to six steps per presentation, and records outstanding debt. The one-step and virtual-clock cases explicitly isolate costs; their FPS is not real-time gameplay FPS. Artificial enemy replenishment and protected HP belong only to fixtures. Enemy counts sampled after a step can fall below the pre-step target when attacks kill enemies.

### Same payload, same rebuilt backend, different VM

Both runtimes were freshly built with matching renderer, pacing, finite guards, compiler configuration and disabled entity prototypes. Each pair uses the same canonical payload and diagnostic configuration. Each run completes **600 fixed steps = 10 seconds of simulation** with four level-one heroes. Raw manifests retain runtime, payload, settings and game hashes.

| VM / enemy target | Guest FPS | Host FPS | Update ms / step | Steps / presentation | Draw ms / presentation | End debt ms |
|---|---:|---:|---:|---:|---:|---:|
| Lua 5.1 / 8 | 20.93 | 20.92 | 12.163 | 2.84 | 11.662 | 24.72 |
| LuaJIT interpreter / 8 | 58.80 | 58.30 | 6.195 | 1.02 | 7.640 | 3.00 |
| Lua 5.1 / 16 | 8.09 | 8.08 | 19.112 | 5.66 | 13.887 | 3072.41 |
| LuaJIT interpreter / 16 | 41.18 | 41.14 | 9.735 | 1.45 | 8.684 | 10.20 |

Evidence: [Lua 5.1 / 8](perf5/release-lua51-same-8/manifest.json), [LuaJIT / 8](perf5/release-luajit-same-8/manifest.json), [Lua 5.1 / 16](perf5/release-lua51-same-16/manifest.json), [LuaJIT / 16](perf5/release-luajit-same-16/manifest.json), adjacent CSVs and [summary](perf5/summary.json).

A repeated **unprobed** 16-enemy VM pair with the current harness has identical payload/settings hashes within the pair: Lua 5.1 **8.22 FPS, 18.785 ms/step, 2,865.48 ms debt**; LuaJIT **40.37 FPS, 9.866 ms/step, 6.30 ms debt**. This reproduces the material improvement; small timing differences are not treated as separate optimizations. [Repeat Lua 5.1](perf5/repeat-unprobed-lua51-16/manifest.json), [repeat LuaJIT](perf5/repeat-unprobed-luajit-16/manifest.json).

This is about **1.96×** improvement in fixed-step update cost. FPS improves more because the old loop falls into catch-up: late frame → more updates → still later frame. At 16 enemies, the old VM accumulates roughly three seconds of debt in this ten-second simulation; the new VM finishes near real time. Both retain all owed simulation work.

The 6,000-step / 100-second LuaJIT run averages **38.07 guest / 38.05 host FPS**, 9.732 ms/step, 1.57 steps/presentation and ends with **63.32 ms** debt. The recorded Lua heap rises from roughly 5.5 to 9.6 MiB; this finite-duration result is not proof of a permanent plateau. [Full trace](perf5/luamath-finite-long-16/diagnostic.csv).

An additional current-harness run with native probes enabled gives New **37.89 FPS**, 10.116 ms/step, 21.18 ms debt; Legacy with the same probe settings and 600 steps gives **39.97 FPS**, 9.797 ms/step, 4.56 ms debt. This is a separate instrumented UI comparison, not an exact repetition of the unprobed VM pair above. [New](perf5/repeat-release-luajit-16/manifest.json), [Legacy](perf5/matched-release-legacy-16/manifest.json).

At **32 enemies**, update remains roughly 17.5–17.8 ms/step before rendering. Real-time FPS is approximately **9**, with growing debt. One CPU cannot sustain 60 simulation steps/s at that cost plus rendering. Removing or suppressing those steps would hide the problem rather than resolve it.

### Profiling and the reported crash

The optional 4 ms timer uses upstream [LuaJIT statistical profiling](https://luajit.org/ext_profiler.html). The initial diagnostic crashed with `Undefined Instruction`, PC `0x0003002C`. The Windows buildvm generator saw profiling disabled while target C saw it enabled, producing incompatible VM layouts/dispatch. The conditional now uses the same explicit flag in both builds. The corrected empty run and 16-enemy run completed and exported 995 and 2,471 samples. The ordinary release executable/library checksums were not changed by that diagnostic rebuild.

With the same profiler-capable library, sampling disabled gives **41.19 FPS**; enabled gives **34.72 FPS**. Callback time is 307.83 ms over that ten-second fixture, and dispatch/scheduling adds further cost. These sampled runs locate costs; they are **not release FPS**. [Control](perf5/profiler-fixed-control-16/diagnostic.csv), [sampled trace](perf5/profiler-fixed-timed-16/diagnostic.csv), [stacks](perf5/profiler-fixed-timed-16/time-profile.csv).

Within sampled **update** residency, 1,342 / 1,528 samples (87.8%) are interpreter state, 153 (10.0%) native state and 33 (2.2%) GC state. Update has 61.8% of all elapsed-residency samples and drawing 32.5%. Native state includes blocked calls, so these are **instrumented elapsed-residency fractions**, not uninstrumented CPU utilization. They support prioritizing interpreter/table traversal costs. No single leaf dominates: common object updates, group iteration, timers, effects and steering all appear.

The earlier general Lua debug-hook profiler does not balance all LuaJIT C/tail returns; its timed LuaJIT fractions are invalid and excluded. Explicit method scopes are balanced but add substantial overhead. [Lua 5.1 call tree](perf5/call-profile.md) provides call volume and inclusive/exclusive diagnostic timings, not production FPS.

### Physics after the finite-vector fix

The diagnostic timer override changes only Box2D's empty timing implementation, not solver code. In the corrected 32-enemy / 600-step trace: **zero bad bodies**, TOI averages **0.02285 ms/step**, total native Box2D **1.590 ms/step**, and update **17.795 ms/step**. The 310 ms TOI collapse is gone. Collision callbacks average 0.645 ms/step inside the binding; timings are nested, so they must not all be added as disjoint categories. [Raw physics phases](perf5/fixed-physics-phases-32/diagnostic.csv).

## Experiments rejected from release

| Experiment | Correctness evidence | Result / decision |
|---|---|---|
| Native full HitParticle with Lua field access | 100 paired lifetime/RNG fixtures | 6.623 vs 6.297 ms/step at 8 enemies; slower |
| Native scalar particle packet with Lua clocks/expiry | 100 paired lifetime/RNG fixtures | No meaningful 32-enemy gain; excluded |
| Dense native enemy mirror | 12,142 exact shadow queries; 200 moved/duplicate-class/fallback fixtures | About 4% isolated update gain; real-time heavy fight remains about 9.5 FPS; excluded |
| Grid threshold 16 instead of 40 | Same finite steering / preserved result order | Slower at 32; retain threshold 40 |
| Persistent/reused grid | Isolated query regressions | No useful gain; diagnostic only |
| Inline Lua separation arithmetic | Same zero/nonzero formula | No measurable gain; reverted |
| Triangle batching alone | Exact render fixture | No FPS improvement alone; ownership/pacing/VM matter more |

Prototype code is retained for review behind `build-native.ps1 -Prototypes`. It is not compiled into the shipped native module. Pure helper speed is insufficient when object-field extraction, synchronization and Lua callbacks dominate the boundary.

## Validation

- Desktop port/render checks pass, including zero-vector and zero-limit regressions.
- Release native tests pass: 500 UID/RNG, 1,000 wander, 300 rectangles, 300 separation, 400 force, 400 paired actual-Box2D steps, 64 previews with GC and 100 retained-text cases. [Results](perf5/release-native-correctness.txt).
- Render capture is byte-identical on both screens against the unbatched reference: rounded geometry, alpha/order and transformed direct/retained text. [Hashes](perf5/release-render-pixels.json).
- New UI tests cover touch, purchases/prices, saved state, lock/reroll, reorder/reserves/sale, passive paging, XP, pause, level progression, death/restart and large-party layout. [Results](perf5/release-integration-new.txt).
- Legacy tests cover actual controller/touch handlers, purchases/save, steering, original pause/resume, level/shop transition and death/restart. [Results](perf5/release-integration-legacy.txt).
- Packaging verifies original main preserved verbatim as `snkrx.lua`, 50 unchanged upstream Lua modules, only four expected upstream patches, equivalent hardware/emulator archives, New/Legacy config-only difference, licenses and absence of test/prototype payloads.

Ordinary production startup passed for New and Legacy: unchanged archive, random seed, no injected fixture or profiler, both screens reach the menu and the emulator process stays alive for 30 seconds. This checks first-frame startup and host process lifetime; sustained guest progression is verified by the separate integration/combat fixtures. [New](perf5/release-production-new.txt), [Legacy](perf5/release-production-legacy.txt).

### Ordinary stock-loop combat

These tests leave the runtime's ordinary `love.run` in place, purchase all four heroes through the real shop and record actual attacks, enemy AI, contacts, effects and projectiles. Only protected HP/enemy replenishment/automation are injected into a separate save identity. Timing hooks are enabled; no statistical profiler or alternate run loop is used.

| UI / roster / level | Enemy target | Measured frames | FPS | Update ms / step | End / max debt ms |
|---|---:|---:|---:|---:|---:|
| New / archer, scout, engineer, swordsman / 1 | 8 | 299 | 58.42 | 5.476 | 9.20 / 16.65 |
| New / same roster / 1, extended run | 16 | 1,199 | 31.89 | 10.877 | 15.25 / 109.16 |
| New / wizard, archer, scout, cannoneer / 3 | 16 | 299 | 21.97 | 12.675 | 210.98 / 286.85 |
| Legacy / same projectile roster / 3 | 16 | 299 | 31.89 | 11.011 | 1.05 / 420.31 |

The extended stock-loop scene records 37.60 seconds of combat and a 4.76→8.51 MiB heap, with max 8.60 MiB. The New projectile fixture includes 16–18 enemies, versus 16 in Legacy: these ordinary runs do not maintain identical trajectories or equal simulated duration. Their UI FPS difference is not an isolated UI-cost estimate. Temporary low FPS and catch-up remain; **stable 30–40 FPS for every roster is not established**.

Raw data and exact injected sources: [8 enemies](perf5/stock-new-colors-8/summary.json), [extended 16](perf5/stock-new-long-colors-16/summary.json), [New level 3](perf5/stock-new-projectiles-level3-16/summary.json), [Legacy level 3](perf5/stock-legacy-projectiles-level3-16/summary.json). Each folder includes the CSV, fixture, game/runtime/settings hashes and result.

### Architectural conclusions

The current renderer/VM can sustain near 60 FPS in the tested 8-enemy scene. The 32-enemy scene cannot: update alone exceeds a 16.67 ms budget. This is measured in Azahar; the exact physical New 3DS budget is not known. Box2D is no longer the main cost after the NaN repair, so replacing it wholesale is not justified by these measurements and would risk collision/gameplay changes.

SNKRX's universal per-object timers, springs, hit effects and table traversals impose repeated interpreter work even on simple particles. A useful next architecture needs bulk object state owned by native code across updates, rather than repeatedly copying Lua table fields into C++ helpers. The implemented particle packet and dense mirror show why crossing that boundary for tiny kernels produces little gain. Approximately 1–2 ms/step of separation or all measured Box2D time would still leave a 32-enemy update close to its entire frame budget, before rendering. The sampled full update's interpreter residency suggests more headroom in bulk common-object/timer work, but cannot quantify an achievable speedup before that implementation is measured.

Static/dynamic geometry already follows Box2D's body types; removing collisions or dropping simulation updates is not an accepted optimization. The retained triangle/vertex work reduces preparation without changing geometry or draw ordering. Further backend replacement requires evidence that rendering, rather than common Lua updates, dominates the representative scene.

No physical SD or firmware change is part of these diagnostics. The current Windows drive list contains only C: and D:; the card is unavailable for installation.

### Empty engine and fixed graphics loads

Both screens are cleared in the GPU tests. Native C2D runs have 30 warmup and 180 measured frames per mode; LÖVEPotion runs have 240 measured frames. All operate at approximately 60 guest/host FPS. Preparation excludes the separately measured synchronization wait. Native framebuffer-only mode spends about 0.124 ms submitting buffers and 16.584 ms waiting; C2D empty spends 0.005 ms preparing, 16.410 ms waiting and 0.293 ms ending the frame.

| Load | Native preparation ms/frame | LÖVEPotion preparation ms/frame | LÖVEPotion wait ms/frame |
|---|---:|---:|---:|
| Empty two-screen GPU frame | 0.005 | 0.038 | 15.141 |
| 128 filled rectangles | 0.100 | 2.659 | 12.527 |
| 512 filled rectangles | 0.341 | 10.488 | 4.732 |
| 128 text strings | 5.889 | 11.226 | 3.999 |
| 128 sprites | 0.180 | 3.699 | 11.492 |
| 128 rotated particle quads | 0.282 | 3.812 | 11.379 |

[Native source/trace/settings](perf5/native-current/manifest.json), [LÖVEPotion traces](perf5/summary.json). Native and LÖVEPotion font rasterization differ; native particle quads use the test texture while LÖVEPotion draws solid rectangles. These are fixed quantity/API preparation comparisons, not byte-identical image comparisons or game-entity updates. Native text also has material preparation cost. Differences between columns include Lua/API/transform/command construction overhead; they cannot all be assigned to the VM alone.

The original runtime's empty draw reports roughly **15.32 ms**, yet empty native and LÖVEPotion loops reach 60 FPS. Most of that apparent drawing cost was synchronization waiting inside the first clear. The release moves it into the explicit wait phase; empty preparation is 0.038 ms. This is attribution and corrected pacing, not a claim that the GPU became 400× faster. [Original empty traces](perf5/empty-official/diagnostic.csv), [release empty](perf5/release-empty/diagnostic.csv).

### Subsystem isolation

The earlier control runtime's static empty arena and frozen objects reach 59.97/59.73 FPS respectively, but its first-clear synchronization is still included in the 15.2 ms draw measurement. [Static](perf5/static-game/diagnostic.csv), [frozen objects](perf5/render-only-game/diagnostic.csv).

The following release tests use the same runtime, four heroes, 32-enemy target, **240 identical fixed-step counts**, one step per presentation and a virtual game clock. They isolate work rather than demonstrate real-time gameplay FPS. A subsystem is disabled only in the fixture, after the same warmup.

| Diagnostic mode | Update ms/step | Draw ms/presentation | Mean objects |
|---|---:|---:|---:|
| Full scene control | 16.884 | 10.703 | 165.5 |
| No Box2D world update | 14.484 | 8.659 | 138.2 |
| No effects-group update/draw | 13.575 | 7.137 | 461.6 |
| No steering update | 14.883 | 10.003 | 152.7 |
| No timer updates | 18.071 | 18.692 | 346.7 |
| Draw callbacks with graphics submissions suppressed | 17.050 | 5.220 | 167.7 |

[Trace summary](perf5/summary.json); raw inputs/CSVs reside in `perf5/release-isolate-*-32/`. Disabling physics/steering changes positions, contacts and attacks. Stopping timers prevents expiry; stopping effects updates prevents effect removal. Their object counts therefore differ, and the deltas cannot be summed as disjoint CPU costs or used as shipping behavior. Timer removal actually becomes slower as objects accumulate. Suppressing graphics submissions retains draw callback execution/RNG but removes drawing APIs only; it is not zero draw-side Lua cost.

## Reproduction

Pinned sources: SNKRX `6b93a64d694d59472375467648868ae4521d6706`; LÖVEPotion 3.0.2 `7f2b36a4fb472287dbb9c55151dbd8b26410b376`; LuaJIT `c6ffc141a8762b41703f9287d63d93622a13dd8f`; lua-https `e1b77046dd3cf1a9f61ddeb63cb39d47c844c089`. Backend Release uses `-O2`; native module/interpreter use `-O3`, hard-float, native `-ffp-contract=off`. Build metadata and source hashes accompany datasets. The 32-bit Windows host compiler archive is checksum pinned by the LuaJIT build script.

```powershell
scripts/build-luajit.ps1
scripts/build-native.ps1 -Lua LuaJIT
scripts/build-lua.ps1 -Original -Native -UI New -CustomRuntime .tools/lovepotion-luajit-build/lovepotion.3dsx -OutputName snkrx3ds-perf5
python scripts/run-perf5.py replay-16 --runtime-path .tools/lovepotion-luajit-build/lovepotion.3dsx --game dist/snkrx3ds-perf5.love --native --early-frame --policy real --enemies 16 --steps 600 --frames 1200 --probe
python scripts/run-release-stress.py replay-stock-16 --game dist/snkrx3ds-perf5.love --enemies 16 --frames 300 --roster projectiles --level 3
python scripts/summarize-perf5.py
```

The ordinary game has a random game seed. Fixtures set 327 only in isolated archives. `pairs`/hash iteration can differ across VMs, so identical input payload does not imply bit-identical whole-game trajectories. Native/Lua helper fixtures verify equal arithmetic, iteration and RNG consumption **within the same VM**. No cross-VM deterministic replay is claimed.
