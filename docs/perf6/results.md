# PERF6 measured results

All FPS here are emulator measurements at 100% CPU and native resolution. Stock-loop values use guest time; diagnostic tables also record independent host time. Times are medians of completed repetitions, not confidence intervals.

## Independent architecture experiments

Three repetitions per variant; same rebuilt runtime within this series. `objects` owns particle lifetime/common clocks/tween state; `graphics` prepares native drawing; `batch` adds equivalent fan-to-triangle preparation to graphics.

| Variant | Enemies | Repetitions | FPS guest / host | Update ms/step | Draw ms/present | Mean objects |
|---|---:|---:|---:|---:|---:|---:|
| none | 16 | 3 | 39.78 / 39.68 | 9.803 | 8.860 | 98.16 |
| none | 32 | 3 | 9.27 / 9.25 | 17.622 | 11.131 | 169.85 |
| objects | 16 | 3 | 41.36 / 40.32 | 9.530 | 8.961 | 97.46 |
| objects | 32 | 3 | 9.35 / 9.34 | 17.202 | 11.508 | 170.71 |
| graphics | 16 | 3 | 41.98 / 40.89 | 9.833 | 8.420 | 96.79 |
| graphics | 32 | 3 | 9.37 / 9.37 | 17.432 | 10.671 | 170.23 |
| batch | 16 | 3 | 43.45 / 42.74 | 9.769 | 8.134 | 97.09 |
| batch | 32 | 3 | 9.46 / 9.45 | 17.673 | 10.130 | 170.26 |

## Final same-runtime control and combined candidate

This separate table uses the final runtime including the RNG-state ownership repair. It must not be silently merged with the preceding runtime revision.

| Variant | Enemies | Repetitions | FPS guest / host | Update ms/step | Draw ms/present | End debt ms |
|---|---:|---:|---:|---:|---:|---:|
| none | 16 | 3 | 40.09 / 39.64 | 9.874 | 8.783 | 25.33 |
| none | 32 | 3 | 9.22 / 9.15 | 17.733 | 11.163 | 1964.42 |
| both-batch | 16 | 3 | 44.06 / 44.03 | 9.561 | 8.249 | 13.55 |
| both-batch | 32 | 3 | 9.60 / 9.59 | 17.130 | 10.072 | 1463.11 |

## Equivalent 256-particle isolated fixture

Exactly 240 one-step presentations / four simulated seconds, 256 live objects. First 60 steps are warmup. The one-step fixture FPS is diagnostic, not ordinary gameplay FPS. Native GPU counters are enabled equally in every variant.

| Variant | Repetitions | Update ms/step | Draw ms/present | Diagnostic FPS | GPU calls | Vertices |
|---|---:|---:|---:|---:|---:|---:|
| none | 3 | 8.532 | 26.772 | 27.20 | 548 | 8468 |
| objects | 3 | 3.882 | 30.697 | 27.66 | 548 | 8468 |
| graphics | 3 | 8.425 | 25.148 | 28.55 | 548 | 8468 |
| batch | 3 | 8.476 | 21.571 | 31.65 | 38 | 21780 |
| both-batch | 3 | 3.906 | 21.316 | 37.50 | 38 | 21780 |

## Ordinary New UI combat: frozen PERF5 against PERF6

Two repetitions, reversed variant order on the second repetition; seed 327 reset before purchases and arena creation. Each run measures 600–605 fixed steps (10–10.083 simulated seconds), with the unchanged production loop. Presentation grouping and wall-clock effects can still change trajectories. FPS ranges show the actual two runs; medians are not proof of stable FPS.

| Stage / roster | Enemies | PERF5 FPS median (range) | PERF6 FPS median (range) | FPS change | Update ms/step PF5 → PF6 | Draw ms PF5 → PF6 | End debt ms PF5 → PF6 |
|---|---:|---:|---:|---:|---:|---:|---:|
| 1: archer/scout/engineer/swordsman L1 | 16 | 44.05 (43.20–44.89) | 46.85 (46.50–47.21) | +6.4% | 9.130 → 9.008 | 7.735 → 7.479 | 4.4 → 12.9 |
| 1: archer/scout/engineer/swordsman L1 | 32 | 9.66 (9.36–9.97) | 10.64 (10.52–10.75) | +10.1% | 16.819 → 16.017 | 9.635 → 9.102 | 1562.4 → 1067.7 |
| 2: vagrant/swordsman/archer/scout L1 | 16 | 52.14 (51.84–52.44) | 54.62 (53.83–55.42) | +4.8% | 9.183 → 9.025 | 5.040 → 4.995 | 5.4 → 7.7 |
| 2: vagrant/swordsman/archer/scout L1 | 32 | 10.53 (10.40–10.66) | 11.44 (11.40–11.47) | +8.6% | 16.500 → 16.145 | 6.928 → 6.770 | 1125.7 → 924.6 |
| 3: wizard/archer/scout/cannoneer L3 | 16 | 38.93 (37.36–40.50) | 44.28 (41.29–47.26) | +13.7% | 11.045 → 10.527 | 4.991 → 5.022 | 7.8 → 9.3 |
| 3: wizard/archer/scout/cannoneer L3 | 32 | 8.98 (8.57–9.39) | 9.67 (9.67–9.67) | +7.7% | 19.500 → 18.388 | 6.997 → 6.824 | 3112.9 → 2328.9 |

## Legacy UI stock-loop cross-check

Stage 3, wizard/archer/scout/cannoneer L3, same 600–605-step protocol.

| Variant | Enemies | Repetitions | FPS median (range) | Update ms/step | Draw ms/present | End debt ms |
|---|---:|---:|---:|---:|---:|---:|
| none | 16 | 2 | 38.76 (34.06–43.47) | 11.126 | 5.816 | 2.1 |
| none | 32 | 2 | 8.74 (8.65–8.82) | 20.177 | 8.846 | 3555.6 |
| both-batch | 16 | 2 | 45.96 (44.67–47.25) | 10.335 | 5.363 | 4.3 |
| both-batch | 32 | 2 | 9.42 (9.42–9.43) | 19.033 | 7.968 | 2816.5 |
