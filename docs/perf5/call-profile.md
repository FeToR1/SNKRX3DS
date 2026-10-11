# PERF5 diagnostic call profile

180 simulation steps; hooks are intrusive. Inclusive time contains children. Hook cost is reported separately. The rows identify call volume and candidates, not production FPS or reliable VM/native time fractions.

| Function | Kind | Calls | Calls/step | Inclusive ms | Exclusive ms |
|---|---|---:|---:|---:|---:|
| [C]:-1 `clear` | C | 360 | 2.00 | 1465.25 | 1465.25 |
| [C]:-1 `draw` | C | 18360 | 102.00 | 634.20 | 634.20 |
| optimizations.lua:598 `draw` | Lua | 540 | 3.00 | 1908.12 | 483.36 |
| [C]:-1 `(for generator)` | C | 196559 | 1091.99 | 463.92 | 463.92 |
| [C]:-1 `?` | C | 11016 | 61.20 | 293.55 | 293.55 |
| engine/game/gameobject.lua:43 `update_game_object` | Lua | 7562 | 42.01 | 1237.52 | 224.74 |
| engine/graphics/graphics.lua:270 `set_color` | Lua | 33480 | 186.00 | 309.51 | 218.35 |
| optimizations.lua:405 `push` | Lua | 11974 | 66.52 | 361.75 | 202.84 |
| optimizations.lua:586 `update` | Lua | 554 | 3.08 | 405.82 | 188.57 |
| [C]:-1 `sleep` | C | 180 | 1.00 | 181.01 | 181.01 |
| optimizations.lua:389 `printText` | Lua | 16740 | 93.00 | 516.60 | 180.10 |
| engine/game/trigger.lua:195 `update` | Lua | 6348 | 35.27 | 432.68 | 161.33 |
| [C]:-1 `setColor` | C | 56956 | 316.42 | 154.97 | 154.97 |
| player.lua:1147 `update` | Lua | 720 | 4.00 | 826.66 | 146.25 |
| engine/graphics/graphics.lua:79 `shape` | Lua | 7416 | 41.20 | 418.40 | 135.36 |
| objects.lua:226 `calculate_stats` | Lua | 2169 | 12.05 | 155.06 | 131.37 |
| [C]:-1 `ipairs` | C | 54659 | 303.66 | 118.12 | 118.12 |
| optimizations.lua:122 `update` | Lua | 4320 | 24.00 | 172.70 | 108.48 |
| engine/game/group.lua:53 `update` | Lua | 1440 | 8.00 | 3192.35 | 107.93 |
| optimizations.lua:415 `print` | Lua | 16740 | 93.00 | 615.51 | 98.90 |
| [C]:-1 `steering_update` | C | 1440 | 8.00 | 98.28 | 98.28 |
| shared.lua:509 `draw` | Lua | 16740 | 93.00 | 248.95 | 93.79 |
| [C]:-1 `translate` | C | 24502 | 136.12 | 83.66 | 83.66 |
| enemies.lua:261 `update` | Lua | 1440 | 8.00 | 889.34 | 80.44 |
| engine/game/hitfx.lua:23 `update` | Lua | 3529 | 19.61 | 102.84 | 73.54 |
| engine/game/group.lua:78 `draw` | Lua | 720 | 4.00 | 2984.50 | 71.14 |
| optimizations.lua:429 `followPoint` | Lua | 540 | 3.00 | 101.27 | 65.54 |
| [C]:-1 `type` | C | 23019 | 127.88 | 62.81 | 62.81 |
| ui.lua:284 `team` | Lua | 180 | 1.00 | 370.77 | 62.65 |
| engine/graphics/graphics.lua:17 `pop` | Lua | 11974 | 66.52 | 83.16 | 60.92 |
| engine/datastructures/table.lua:330 `any` | Lua | 4601 | 25.56 | 105.95 | 58.03 |
| engine/game/springs.lua:16 `update` | Lua | 3425 | 19.03 | 128.71 | 58.00 |
| [C]:-1 `present` | C | 180 | 1.00 | 55.88 | 55.88 |
| [C]:-1 `next` | C | 23764 | 132.02 | 53.32 | 53.32 |
| optimizations.lua:28 `snapshotCells` | Lua | 1440 | 8.00 | 52.48 | 52.48 |
| [C]:-1 `separate` | C | 1440 | 8.00 | 50.57 | 50.57 |
| [C]:-1 `line` | C | 1532 | 8.51 | 46.56 | 46.56 |
| engine/game/parent.lua:10 `follow_parent_exclusively` | Lua | 4320 | 24.00 | 44.82 | 44.82 |
| engine/math/spring.lua:14 `update` | Lua | 6141 | 34.12 | 44.05 | 44.05 |
| optimizations.lua:60 `syncRectangle` | Lua | 3135 | 17.42 | 93.50 | 43.33 |

The full directed call tree is in [call-edges.csv](profile-calls-contact-8/call-edges.csv), with function identities in [call-profile.csv](profile-calls-contact-8/call-profile.csv). Hook overhead and allocator scope are in [profile-overhead.txt](profile-calls-contact-8/profile-overhead.txt).

Instruction sampling counts interpreted Lua instructions, not time spent inside native libraries; native contact/physics/render-wait probes provide separate elapsed-time evidence.
