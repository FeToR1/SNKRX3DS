# PERF6: native particles and batched drawing

## Changes

- The [C++ pool](../../../native/perf6.hpp) stores particle position, movement, tween values, and clocks across steps. Adjacent particles update in one call. The [Lua adapter](../../../port/perf6.lua) restores original components when a particle needs custom behavior or its public fields change.
- The renderer batches filled rectangles and particles and retains glyph packets for supported text. It preserves geometry, colors, transforms, and draw order. Custom callbacks use the original draw path.
- [CTR fan batching](../../../scripts/patch-perf6-fans.py) joins compatible triangles and raises the fixed vertex buffer from 0.844 MiB to 2.531 MiB. The [RNG fix](../../../scripts/patch-rng-state.py) owns the returned state string and preserves the random sequence.

PERF6 uses LuaJIT with JIT and FFI disabled, Box2D, finite steering, and refresh-aware pacing. The fixed-step accumulator keeps all elapsed time.

## Measurements

Azahar 2126.2 in New 3DS mode at 100% CPU, 1× resolution, and seed 327. The stock-loop tests use the original AI, attacks, and physics. Each pair covers about 600 steps, with two repetitions in reversed order.

| Arena level | Enemies | PERF5 median FPS | PERF6 median FPS |
| --- | ---: | ---: | ---: |
| 1 | 16 | 44.05 | 46.85 |
| 1 | 32 | 9.66 | 10.64 |
| 2 | 16 | 52.14 | 54.62 |
| 2 | 32 | 10.53 | 11.44 |
| 3 | 16 | 38.93 | 44.28 |
| 3 | 32 | 8.98 | 9.67 |

The 100-second projectile fight averaged 33.59 FPS with 16–20 enemies. At 32 enemies, Lua updates can consume the full frame budget before drawing. The isolated 256-particle fixture improved from 27.20 to 37.50 diagnostic FPS and cut GPU submissions from 548 to 38 when fan batching was enabled.

[Full measurements](results.md) · [Stock-loop data](stock-medians.json) · [Same-runtime comparison](final-matched-medians.json) · [Hardware observations for PERF5](hardware-user-note.md)

## Validation

All six mode captures and the mass-particle fixtures matched pixel for pixel. Paired checks exercised particle lifetime, fallback, slot reuse, draw state, and random draws. Equal-work traces use a virtual clock and canonical trigger order to account for [LuaJIT hash-order variation](cross-process-randomness.json).

The game build checks compare both UIs, hardware and emulator payloads, bundled licenses, and the SD archive. Integration and startup results are in [release validation](release-validation.md). [Image checks](pixel-equivalence.json) · [Mass fixture checks](mass-equivalence.json) · [Toolchain and hashes](source-provenance.json)

## Reproduction

See the [build guide](../../build.md). The default `-Original -Native` game uses `BothBatch` with a PERF6-capable runtime. `-Perf6 Off`, `Objects`, `Graphics`, `Batch`, `Both`, and `BothBatch` select comparison modes. Pass `-OutputName` to save a comparison alongside the release.

```powershell
.\scripts\build.ps1
.\scripts\build.ps1 -Azahar
.\scripts\build-lua.ps1 -Original -Native -UI Legacy
.\scripts\build-lua.ps1 -Original -Native -UI Legacy -Azahar
python scripts/verify-game-build.py
python scripts/verify-perf6-evidence.py
```

Run the PERF6 emulator scripts sequentially. The historical PERF5 comparisons use the frozen runtime and archives listed in the manifests. [Historical artifact hashes](release-artifacts.json) · [Environment](environment.json)
