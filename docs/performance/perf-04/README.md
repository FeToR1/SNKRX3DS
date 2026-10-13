# PERF4: dual-screen UI and native helpers

## Changes

- Added the touch shop and battle HUD while keeping the original game world, handlers, and Box2D simulation. The arena fits in a 392×232 area on the top screen.
- Cached stats, text, follower distances, and shape geometry. Spatial queries and steering reuse data and allocate fewer temporary tables.
- Added C++ helpers for UID, wander, separation, rectangle vertices, and batched steering. The paired tests checked exact values, RNG order, and 400 Box2D steps.
- Tied spatial snapshots to their groups, destroyed temporary tooltip worlds, and fixed a renderer transform-stack leak. The fixed loop keeps elapsed time and runs up to six 1/60-second steps per presentation.

## Measurements

Azahar 2126.2, New 3DS mode, 100% CPU, 1× resolution, and seed 327. PERF2 and PERF4 used the same four-hero rosters and enemy targets. Short cases ran for 120 displayed frames. The original spawners could add enemies, and faster builds could simulate less time in the same frame count.

| Scene | PERF2 FPS | PERF4 FPS |
| --- | ---: | ---: |
| 2 enemies | 19.08 | 21.91 |
| 8 enemies | 9.24 | 13.08 |
| 16 enemies | 6.10 | 7.78 |
| 32 enemies | 3.66 | 4.72 |
| Level-3 projectiles, 16+ enemies | 4.99 | 5.90 |
| Shop | 20.74 | 42.39 |

The 1,800-frame stress test averaged 6.19 FPS and accumulated 110.73 seconds of simulation debt. Lua usage peaked at 12.68 MiB, including the metrics buffer. Enemy updates, steering, queries, and geometry synchronization dominated. Box2D time is included in update time. The draw column measures CPU command preparation.

Caching rounded corners reduced draw submission from 30.035 ms to 26.446 ms in a 540-rectangle test, with identical framebuffers and a 50.138 ms full frame in both runs. The C++ Trigger and Springs prototypes passed behavior checks and ran slightly slower, so they were dropped.

[Benchmark manifest](benchmarks/manifest.json) · [Frame traces](benchmarks/) · [Summary](benchmarks/summary.json) · [Optimization journal](optimization-log.md)

## Validation

Desktop and Azahar tests exercised native math, retained text, renderer transforms, group cleanup, tooltip lifetimes, and original shop handlers. Integration covered touch cancellation, buying, saving, reordering, selling, item upgrades, pause, level transitions, and restart. The 30-second startup test checked the ordinary build and rendering on both screens. [Test results](../../test-results/) · [Startup log](../../test-results/production-smoke.txt)

The historical build used SNKRX revision `6b93a64d694d59472375467648868ae4521d6706` and LÖVE Potion revision `7f2b36a4fb472287dbb9c55151dbd8b26410b376`. The New UI build was installed on the SD card and verified by reading back its SHA-256. Firmware checksums and game saves were preserved. Performance measurements in this report come from Azahar.
