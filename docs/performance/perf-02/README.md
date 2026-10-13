# PERF2: first optimizations

## Changes

- Cached the original stat curves, input state, and text layouts. Short strings use `TextBatch`.
- Reduced temporary allocations in steering and group queries. Large groups use a live spatial index for enemy separation.
- Shared follower distances and cached local Box2D geometry. Idle animation and health bar updates do less work while their timers keep running.

The build keeps Box2D and the 1/60-second simulation step. Its lower screen samples update time, draw time, simulation steps, enemy count, and Lua memory every eighth frame.

## Measurements

Azahar 2126.2, 100% CPU, 1× resolution, profiling off, seed 327, and three level-one heroes (vagrant, swordsman, archer). The baseline archive is `.tools/performance-before.love`.

| Scene | Baseline FPS | PERF2 FPS |
| --- | ---: | ---: |
| Main menu | 19.94 | 29.92 |
| Shop and loading | 19.61 | 20.73 |
| Arena before enemies spawn | 22.47 | 26.24 |
| Eight enemies, 120 frames | 8.46 | 9.94 |
| 32 enemies, 60 frames | 3.35 | 4.67 |

An earlier one-hero test with eight enemies reached 12.04 FPS at 100% CPU and 59.83 FPS at 300%. The 300% run probed clock sensitivity. Azahar 2126.2 leaves the New 3DS CPU configuration request unimplemented, so these runs cannot calibrate hardware FPS. [Azahar CPU timing](https://github.com/azahar-emu/azahar/blob/2126.2/src/core/core_timing.h) · [CPU configuration handler](https://github.com/azahar-emu/azahar/blob/2126.2/src/core/hle/service/ptm/ptm_sysm.cpp)

On physical New 3DS, the player reported about 30 FPS in the shop, 60 FPS with one or two enemies, and 25 FPS with roughly eight enemies and two or three heroes. Other early runs reported about 10 FPS at 15 enemies and 20 FPS with four heroes and seven enemies. These figures came from the in-game counter on early builds.

## Validation

Desktop differential tests covered input, text, follower spacing, Box2D shape replacement, stat curves through level 5000, steering, spatial queries, health bars, and effect timing. `test-port.ps1` and `test-render.ps1` run the port and renderer checks. To replay a preserved PERF2 archive, pass `.tools/performance-perf2.love` to `scripts/benchmark-game.ps1 -GameArchive`.

[PERF4 follow-up](../perf-04/README.md)
