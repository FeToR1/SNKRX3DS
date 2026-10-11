# Optimization journal

## 2026-10-11: baseline checkpoint

- Existing original SNKRX gameplay runs through LÖVEPotion 3.0.2. Upstream remains unchanged.
- Local rollback checkpoint: `55ba60f`; PERF2 and PERF3 game archives are retained in ignored `.tools/`.
- Installed Azahar 2126.2, CPU 100%, native resolution. These measurements are emulator results, not New 3DS predictions.
- Controlled four-hero, 15-enemy test: PERF2 6.82 FPS; PERF3 7.60 FPS. Improvements: cached base statistics and ancestry, deferred spatial indexing, rectangle synchronization, scalar wander and cheaper separation loops. Differential behavior tests passed.
- Deep profiling is intrusive: use its inclusive timings to find candidates, not to compare FPS. Approximately six simulation steps per displayed frame at this load. Aggregate update dominates CPU submission time; presentation/GPU cost still needs separate measurement.
- User hardware PERF2 observations: one hero/eight enemies approximately 50 FPS; 15 enemies approximately 10 FPS, update 50 ms/draw 5 ms; four heroes/seven enemies approximately 20 FPS, update 25 ms. Hero identities are uncertain.
- Next: lightweight distributions and presentation timings; additional measured optimizations; shared Legacy/New UI configurations; integration and long-session validation; final SD installation only after validation.

## Lightweight measurements and rejected experiment

- PERF3 4 heroes/15 enemies: frame mean 129.70 ms, median 133.47 ms, p95 149.86 ms, p99 168.20 ms. Update 105.00 ms, draw submission 14.20 ms, present 0.31 ms, physics inclusive 9.31 ms. Raw CSV is retained in `.tools/perf3-metrics-4h15.csv`.
- Experiment: scalar applied-force/seek helpers, direction caching for HitParticle, skipping exactly resting named springs. Differential tests passed, but identical 120-frame test gave 7.59 FPS against 7.66 FPS, update 105.41 ms against 105.00 ms. No meaningful measured benefit: reverted, patch and results retained in `.tools/rejected-particle-steering-springs*`.
- Short presentation call does not account for synchronization elsewhere in native frame handling. Keep the difference between complete frame duration and measured phases visible; do not call it measured VBlank/GPU cost.

## New UI, integration and native prototype

- Shared `port/ui.lua`, selected by generated `port_config.lua` and `build-lua.ps1 -UI Legacy|New`. Upper arena fits its original 384×216 bounds in 392×232; physics/world dimensions remain 480×270. Lower shop has touch cards, lock/reroll/shop level, team ordering/sales/reserves and item upgrades/sales. Battle panel shows team HP/cooldown and class information. Original option screens remain accessible through a scaled compatibility view.
- Initial same-load UI comparison: shop 20.73 → 44.14 FPS; 4 heroes/15 enemies 7.66 → 7.56 FPS (no demonstrated battle improvement). Heavy frame draw submission 14.20 → 13.06 ms; update still dominates.
- Real-handler integration PASS: touch menu, canceled drag-off purchase, quick single purchase with correct price/card removal/save, lock, 2-gold reroll, GO, left/right battle input, death and restart. Isolated benchmark save only. Initial test failure came from a previous test run's persisted party; fixed with one-time fresh-run fixture, retaining real save/load afterward.
- Fixed-loop audit found `min(dt, 0.1)` silently discarded elapsed time after long frames. Now accumulated time is retained, with at most six steps in one rendering batch and explicit remaining simulation debt. This is responsiveness protection, not evidence of real-time performance under overload.
- Installed missing devkitPro portlibs and patch tool; built LÖVEPotion tag 3.0.2 (`7f2b36a4fb472287dbb9c55151dbd8b26410b376`) locally with an optional C++ module. Prototype UID, wander and rectangle helpers retain double arithmetic and RNG consumption. They are not enabled in production pending exact-output and A/B verification.

## Native experiments and renderer validation

- UID, wander, rectangle, separation, force summation and batched steering passed exact-value tests in Azahar, including RNG continuation and 400 paired Box2D ticks. Custom steering methods keep the Lua path.
- Rounded-corner trig cache: 540-rectangle static scene, both framebuffer images byte-identical; draw submission 30.035 → 26.446 ms (11.95% less). Full frame stayed 50.138 ms due quantization/waiting: this is a CPU submission improvement, not higher FPS in that fixture.
- Full C++ Trigger prototype passed 800 ticks covering all timer types, tweens, random delays, callback ordering/replacement/cancellation and propagated errors, but same-load four-hero/16-enemy test measured 7.69 vs Lua 7.83 FPS. Reverted; prototype retained under `.tools/rejected-native-trigger*`.
- Native Springs prototype passed twelve springs and custom callbacks across 1,200 ticks but measured 7.73 vs Lua 7.83 FPS. Reverted; prototype retained under `.tools/rejected-native-springs*`.
- Expanded real-handler integration passed touch cancellation, wrong touch ID, purchase/save, lock, reroll, team reorder/save, reserve sale, nine-item paging/XP/level-up/sale, GO, left/right, pause/resume, level completion → level 2, death/restart.
- Functional tests alone missed incorrect world rendering in the locally compiled runtime. Actual GPU framebuffer capture caught it before SD installation. `TempTransform(graphics, matrix)` delegated to a constructor that pushed once, then pushed again but popped only once. This leaked transforms through text/image draws and collapsed the subsequent arena transform. Corrected in the dependency with an idempotent patch; added a repeated retained-text transform invariant test. This bug belongs to the selected source tag, not an established cause of the user's original hardware slowdown.
- Diagnostic `transformPoint` and inverse returned zero because `single_view(result)` copied the destination. Changed destination to a span referencing `result`; added round-trip checks.
- Early native/UI battle timings with the leaking runtime are exploratory only. Final comparisons must use validated rendering. Baseline and final fixture now seed both Random and love.math, and all 32 fixture enemies start inside the unchanged arena.
- Benchmark alias is protected against concurrent runs. One overlapping test launch invalidated that launch's module reads; stopped its own processes and reran serially. No production or SD files were affected.

## Memory lifetime and final UI checks

- A Lua 5.1 weak-key map of group snapshots contained object → group references, retaining completed groups. Snapshots now belong to the group, and destruction clears spatial caches. Desktop weak-value/GC regression passes.
- Original stat tooltips create a Box2D world whose registry callbacks capture the group. Explicit world destruction is necessary. Their hidden HP/EffectBar objects also remained in the screen's effects list: preview players/bars now retire through normal group deletion. Sixty-four native comparisons verify identical stat/string values and RNG consumption, destroyed worlds, removed bars and collection of completed preview players.
- Extra New UI descriptions preserve the game's Random state; isolated real GPU draw verifies the invariant. Original gameplay draws can themselves consume RNG, so an overbroad whole-draw assertion was replaced by this scoped check; that test launch was discarded.
- Some names in the historical source are disabled heroes (`saboteur`, `necromancer`). Capacity/stress fixtures now use playable heroes; colors roster is archer/scout/engineer/swordsman, not an assertion about the user's exact party.
- Full real-handler integration passes touch economy, reorder/save/reserves, nine-item paging/XP/sale, pause/resume, transitions through the original third-level passive choice to level four, quick B, death/restart and twelve-hero capacity. It invokes original level-completion handlers; it does not claim a natural complete run.
- Captured actual GPU frames at 400×240/320×240 verify the arena transform, legible touch shop/options/passives and twelve-hero layout. Production archive parity verifies 50 untouched upstream modules, four expected pack-time patches and identical gameplay for New/Legacy.
- Final measurement suite records archive/runtime hashes and emulator settings. Restarted after the final memory fix so the published table refers to the distributed payload. File polling tolerates the brief empty file between truncation and writes; runtime failures stop the run.

## Final published measurements and verification

- Completion polling exposed a race: the completion marker preceded CSV export, and the runner could stop the writer. Export now precedes the marker, and the runner additionally requires the quit status after its final export. The affected baseline eight-enemy case was rerun; all published cases have complete, nonempty combat CSVs.
- Audited the native differential test itself: references must come from pristine Random/Physics/steering modules in a separate environment, rather than live methods already replaced by optimization. Reran the strengthened suite successfully, including 400 paired real Box2D steps and 64 preview lifetime/RNG checks.
- Final complete-frame FPS, four heroes, CPU 100%, native resolution: 2 enemies 19.08 -> 21.91; 8 enemies 9.24 -> 13.08; 16 enemies 6.10 -> 7.78; 32 enemies 3.66 -> 4.72; level-three projectile party 4.99 -> 5.90. Shop 20.74 -> 42.39. These are emulator measurements, not hardware predictions.
- The 1,800-frame stress test completed, but averaged 6.19 FPS and accumulated 110.73 seconds of simulation debt. Stable 60 FPS and real-time heavy combat remain unachieved. Preserving elapsed time exposes overload instead of silently discarding it.
- Hidden-window keyboard and movie automation could not reliably exercise the ordinary production archive. Its separate smoke test checks startup and both screens only; real-handler integration and the unchanged production ZIP validation remain separate evidence. Emulator run/state and full configuration bytes are restored after smoke tests.
