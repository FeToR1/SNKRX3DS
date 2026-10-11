# Final release checks and remaining costs

All native/render/New/Legacy integration tests and both ordinary 30-second startup tests completed. Both render framebuffers match the preserved PERF5 reference byte for byte. The eight canonical-order equivalence traces each contain 600 equal one-step object/enemy/time samples.

## Instrumented 32-enemy diagnosis

These scopes add overhead. Values below are instrumented, not production FPS, and native owned particle work does not enter the original common/timer scopes. Exclusive values exclude nested instrumented methods; they are still not disjoint from all native probe categories.

| Scope | Calls | Inclusive ms/step | Exclusive ms/step |
|---|---:|---:|---:|
| enemy | 19200 | 11.288 | 3.456 |
| common | 34918 | 5.931 | 3.246 |
| separation | 18773 | 2.494 | 2.494 |
| steering | 21600 | 1.547 | 1.547 |
| timers | 19108 | 1.184 | 1.184 |
| stats | 21722 | 1.045 | 1.045 |
| player | 2400 | 2.411 | 1.004 |
| wander | 18773 | 0.644 | 0.644 |

Whole instrumented update: 20.625 ms/step; native physics 1.157 ms/step, binding collision callbacks 0.518 ms/step (nested, do not add them twice).

## 100-second stock-loop projectile fight

New UI, arena level 3, wizard/archer/scout/cannoneer L3, 16 replenished enemies. The unchanged production loop executes every owed simulation step.

Completed 6000 steps / 100.000 simulated seconds in 99.997 guest wall seconds; average 33.59 FPS, 11.915 ms/step, 5.200 ms draw/present. End/max debt: 11.33/309.23 ms. Lua heap start/end/maximum: 6.08/4.74/9.63 MiB. Maximum objects/effects/projectiles: 307/273/6. Actual enemy range: 16–20; the target is a minimum, and original spawning continues.

This finite-duration result does not prove a permanent memory plateau or stable per-frame FPS. Native pool/vertex memory is outside the reported Lua heap. Raw frame timing and all object counts are retained in release-long-projectiles-l3-16/frame-metrics.csv.
