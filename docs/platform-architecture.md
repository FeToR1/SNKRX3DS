# Developer notes

The port uses the original game from `upstream/SNKRX/`. Packaging applies compatibility and optimization patches to copies of upstream files.

| Area | Source |
| --- | --- |
| Game loop, platform APIs, and assets | `port/main.lua`, `port/compat.lua` |
| Dual-screen UI and touch input | `port/ui.lua`, `port/design.lua` |
| Streaming music and cached sound effects | `port/audio.lua` |
| Lua optimizations and C++ bindings | `port/optimizations.lua`, `port/perf6.lua`, `port/native_bridge.lua`, `native/` |
| Benchmark fixtures and experimental code | `tests/`, `diagnostics/`, `experiments/` |

Hold a card for 0.45 seconds to inspect it on the top screen. Short taps use the original shop actions. In battle, the bottom screen shows the party, HP, cooldowns, and touch controls. Sound uses streamed OGG music and a shared cache of 16 effects with up to 12 concurrent voices. The CTR audio patch restores pitch control, initializes static buffers, and fixes a pause mutex issue.

## Alternate builds

Build the standard runtime first, then use `build-lua.ps1 -Original -Native -UI Legacy` for the older UI. Add `-Azahar` for its emulator build. Use `-OutputName` to keep multiple experimental builds side by side under `dist/variants/`.

```powershell
.\scripts\build-native.ps1 -Optimizations Off
.\scripts\build-lua.ps1 -Original -Native -Optimizations Off -OutputName snkrx3ds-game-unoptimized
```

The unoptimized build keeps correctness and compatibility fixes, including finite steering, transforms, frame pacing, and the Lua 5.1 `Group:update` patch. `-Perf6 Off` disables just the PERF6 changes. `-Prototypes` on `build-native.ps1` enables the PERF5 experimental modules.

Run `make` from `experiments/bootstrap/` in the devkitPro shell for the libctru demo. Run `build-lua.ps1` without arguments for the Lua prototype or `build-windows.ps1` for the desktop wrapper.

## Checks

Run `test-lua.ps1`, `test-port.ps1`, `test-render.ps1`, and `test-audio.ps1` from `scripts/` for desktop checks. After building both UI variants for 3DS and Azahar, run `python scripts/verify-game-build.py` to check payloads, licenses, and SD archives.

The packager sorts archive entries, fixes metadata, and writes source and runtime hashes to `build_manifest.json`. Identical sources and tools produce identical hardware archives.

[Performance reports](performance/README.md) · [UI design](design/README.md) · [Initial port plan](port-plan.md)
