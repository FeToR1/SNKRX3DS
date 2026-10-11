# PERF5 research log

Production baseline: PERF4 commit `13693a9`; backups in `.tools/perf4-control`.
Physical SD remains the validated PERF4 New UI until a replacement passes tests.

## Clock and baseline audit

- LÖVEPotion's 3DS timer reads `svcGetSystemTick` and converts the fixed ARM11 system clock. It measures emulated elapsed time in Azahar, not an independent host CPU clock.
- Azahar 2126.2 has an independent host steady-clock query (`svcGetSystemInfo`, type `0x20000`, parameter `1`). The optional native diagnostic helper uses it; gameplay does not. Source: [Azahar SVC implementation](https://github.com/azahar-emu/azahar/blob/2126.2/src/core/hle/kernel/svc.cpp).
- At CPU 100%, New 3DS, frame limit 100%, resolution 1×, independent native framebuffer/Citro2D modes average 16.714 ms, with host and emulated durations matching approximately 1:1. Native and empty LÖVEPotion loops reach approximately 60 FPS.
- `ConfigureNew3DSCPU` is unimplemented in the installed emulator: both default and speedup requests are logged. New 3DS mode alone therefore does not establish equivalent physical CPU/cache performance. Do not present these FPS as hardware measurements or use manual 300% clock as proof.
- Empty official and source-built runtimes both average approximately 16.675 ms after warmup. Early controlled Lua-only game tests have essentially equal costs (about 47.6/47.7 ms per step, including unusual contact spikes); these exploratory runs precede canonical archive timestamps and native probes.

## Loop/isolations: preliminary findings

- One-step versus catch-up modes use the same seeded roster, eight enemies and 240 fixed simulation steps. Rendering frequency and wall-time-dependent gameplay checks differ, so their resulting states need not match; these are loop-policy diagnostics, not exact-state speedup comparisons. Production does not use one-step slow motion.
- Found transient native-world update costs around 310 ms in one-step runs. They are absent in some isolation/instrumentation runs. Cause is still under investigation; no conclusion that all physics is expensive.
- The original graphics-free prototype skipped draw callbacks, changing RNG consumption. Its `one-no-graphics-8` result is invalid as an isolated graphics cost and excluded from conclusions. The corrected `one-no-gpu-commands-8` invokes original callbacks while suppressing only primitive/text commands.
- Draw includes graphics synchronization. Empty loops report roughly 15 ms in frame preparation despite almost no geometry, proving that the entire draw field cannot be called CPU submission time. Added opt-in native counters around `C3D_FrameBegin`, Box2D step, Lua contact callbacks and deferred destruction; counters are disabled in production.
- Added a diagnostic virtual gameplay clock to compare equal simulation work when original mechanics read `love.timer.getTime`. Profiling and frame clocks retain the real emulated counter. This mode is explicit, test-only, and must be followed by ordinary real-time game measurements.

## Deep profiling

- Native call/return hooks collect function identities, call edges, inclusive/exclusive emulated ticks, and actual Lua allocator calls/bytes. Hook work is measured separately and subtracted from completed scopes. Lua C scopes can contain Lua callbacks; exclusive rows avoid double counting. Native heap/GPU allocation and Lua VM interpreter instruction time are not identical to these counters.
- Full hooks are intrusive: 60 early simulation steps record about 3.512 seconds of hook work; 180 steps about 11.833 seconds. Their complete frame timings cannot be used as normal FPS results.
- Instruction sampling every 5,000 Lua instructions costs about 35.5 ms over 240 steps plus rendering in its first test. It samples Lua instruction work, not native-library residency. Top samples include tagged text drawing, common GameObject updates, Player/stat work, timers and group iteration.
- Call tree shows tens of thousands of glyph/color/iterator calls in short scenes. Raw function and call-edge CSVs are retained. More substantial VM/entity granularity experiments follow, rather than assuming all cost is steering math.

## Interpreter prototype

- Built ARMv6k hard-float LuaJIT from `c6ffc141a8762b41703f9287d63d93622a13dd8f`, with JIT and FFI disabled, system allocator. No executable-code allocation or firmware changes.
- Relinked the same backend object files, replacing only the Lua library and its bit module. Runtime startup, API compatibility, gameplay semantics and real scene benefit still require tests.
- Initial build uses LuaJIT's explicitly predictable hash-seed option only for the local prototype, not an approved production configuration. The upstream comments explicitly warn that it does not guarantee identical table iteration across VMs.
- Cross-build needed a 32-bit host compiler for LuaJIT's bytecode generator. Downloaded a pinned mingw-builds release into `.tools`; devkitPro libraries were not overwritten.

## Backend and entity experiments (ongoing)

- Adjacent independent triangle batching preserves both framebuffer captures byte for byte; battle benefit alone was within noise. Fans/strips and state boundaries remain separate.
- Moving audited temporary DrawCommand arrays into the queue instead of cloning them reduced draw cost in the virtual-clock one-step test (16.75 to 10.47 ms including waits); ordinary catch-up still needs separate validation, and this number is not production FPS.
- Full rebuild with LuaJIT headers and the CTR PS random service is reproducible with `build-luajit.ps1` and `build-native.ps1 -Lua LuaJIT`. JIT/FFI remain disabled; the fixed hash seed is confined to earlier exploratory prototypes.
- Complete native HitParticle update (tween, common-component clocks, expiry callback, movement) passed 100 differential lifecycle/RNG/fallback fixtures against pristine GameObject/shared Lua. Timing and acceptance remain to be measured; it is diagnostic-only.
- Citro3D SYNCDRAW calls FrameSync, which waits for a fresh VBlank even if a refresh was already missed. Moving the wait before timer.step alone does not eliminate the 30-FPS trap after expensive updates. A refresh-counter-aware pacing prototype retains blocking command-queue safety and is under test. [Primary source](https://github.com/devkitPro/citro3d/blob/master/source/renderqueue.c).
- Installed Box2D 2.4.1 has an unsupported-platform timer returning zero. A diagnostic timer override preserves every other installed object byte for byte and the empty timer ABI. The first 16-enemy phase run had normal solver costs, so the intermittent 300-ms spikes remain unresolved; do not claim a solver rewrite fixes them.

## Correcting the historical denominator

- PERF4 `update_ms` is per displayed frame and includes all catch-up steps, not per single simulation step. In its retained `new-4h8e-frame-metrics.csv`, mean update/present is 30.09 ms, while total update / total steps is 9.956 ms. Comparing the former to PERF5 single-step time would inflate the claimed speedup.
- Refresh-aware pacing improved the first ordinary 8-enemy catch-up test to 48.81 guest FPS / 48.79 host FPS over 600 steps, with 3 ms end debt. This is preliminary, not proof of stable 60 FPS or a physical-console measurement.

- Filtering the historical file to exactly `arena-enemies`: mean update/present 51.853 ms, total update/steps 11.448 ms, 4.529 steps/present. Always keep the scenario and denominator explicit.

## Heavy-scene regression audit

- Current 32-enemy ordinary catch-up test: 4.05 FPS, 40.115 ms/step, ~15.3 seconds end debt over 600 steps. This prevents treating the prototype as finished or installing it on the physical SD.
- The 32-enemy virtual-clock fixture reproduces large native physics spikes as well, so wall-time-dependent gameplay is not their sole cause.
- Earlier spatial-grid activation at 16 enemies and reuse of index/query arrays did not improve the 32-enemy whole-step measurement; these variants remain diagnostic-only.

## Finite steering and VM-dependent helper selection

- The installed Box2D timer override identified the repeated ~310-ms stall in `solveTOI`, with two nonfinite bodies already present before the step. Exactly coincident enemies produced `0/0` in both Lua and native separation. A zero separation direction now contributes zero, without random tie-breaking or RNG consumption. Zero force/velocity with a zero limit also stays zero. This intentionally repairs an invalid original state; all nonzero arithmetic order is retained.
- The corrected 32-enemy real-clock run has zero nonfinite bodies and improves from 4.05 to 7.91 FPS, but still accumulates 3.37 seconds debt over 600 steps. Earlier grid activation remains slower even after this repair: 6.60 FPS / 6.03 seconds debt. Do not integrate that variant.
- LuaJIT's interpreter makes direct Lua table operations cheaper than the old native helpers' repeated Lua C API field accesses. With native UID retained and table math in Lua, first real-clock runs give 58.29 FPS (8 enemies), 39.94 FPS (16), and 9.26 FPS (32). The heavy scene still exceeds the simulation budget. These are emulated measurements at CPU 100%, not hardware results.
- Native correctness includes coincident separation and zero-force tests; desktop coverage includes coincident separation, zero-vector truncation and stationary zero-limit steering. No production archive or physical SD replacement has been made.
- LuaJIT's call/return hooks do not have Lua 5.1's balanced tail/C return behavior. The exploratory `luamath-profile-32` accumulated unclosed scopes; its inclusive/exclusive times are invalid and must not be used for timing attribution. Its invocation counts remain diagnostic. The existing Lua 5.1 profile and native phase probes remain the timing evidence; add explicit scope reconciliation before using LuaJIT hook timings.

## Completed native packet experiments and sustained workload

- Dense native separation mirrors ordered object positions once per step and synchronizes every physics position read; a 360-step shadow run compared 12,142 queries exactly against Lua, without errors. A 200-case native fixture additionally covers movement, duplicate class queries and unsupported-ID fallback. It only improves virtual step cost from ~16.8 to ~16.1 ms and does not solve ordinary catch-up debt (9.51 FPS / 1.50 seconds debt). Keep it diagnostic-only, with explicit destruction and no global strong reference to retired groups.
- A second complete particle lifecycle prototype moves validation to LuaJIT and sends scalar tween/movement data across one native boundary. Both native variants passed 100 lifecycle/RNG cases each, but ordinary heavy-scene cost remains ~17 ms/step. Neither entity prototype is enabled in production; `build-native.ps1 -Prototypes` explicitly includes them for reproduction.
- Inlining separation's distance/normalize/length arithmetic did not beat the control beyond noise. Keep its measured results for rejection evidence, then restore the control implementation for production.
- Balanced coarse scopes use the real diagnostic clock, not the virtual gameplay clock. `scopes-luamath-32` accidentally captured virtual time and its zero timings are invalid; `scopes-clocked-luamath-32` fixes this. Explicit scopes add about 4 ms/step compared with uninstrumented control, so their timings identify workload composition rather than exact production percentages. The common-object update and native boundary work remain substantial even when separation is faster.
- First 6,000-step / 100-second simulation run with 16 enemies averages 38.07 emulated FPS / 38.05 host FPS, 9.732 ms/step; end debt is 63 ms, sampled debt normally 2–16 ms, no nonfinite bodies. Lua heap sample means rise from ~5.5 to ~9.6 MiB; this is not proof of an indefinite memory plateau. The target is a maintained minimum; actual post-step enemy count ranges 4–16 as normal combat removes enemies.
