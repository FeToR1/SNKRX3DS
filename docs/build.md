# Build and install

On Windows, install Git, Python on `PATH`, 7-Zip at `C:\Program Files\7-Zip`, and devkitPro at `C:\devkitPro`. Run this in the devkitPro MSYS2 shell.

```sh
pacman -S --needed 3ds-dev cmake git patch python pkgconf \
  3ds-liblua51 3ds-physfs 3ds-box2d 3ds-lz4 3ds-curl \
  3ds-libjpeg-turbo 3ds-libpng 3ds-libvorbisidec 3ds-libogg 3ds-libmodplug
```

From the project root in PowerShell, fetch the upstream submodule and build SNKRX3DS.

```powershell
git submodule update --init --recursive
.\scripts\build.ps1
```

Extract `dist/release/snkrx3ds-game-sd.zip` to the root of your SD card and launch the game from Homebrew Launcher. Console audio uses `/3ds/dspfirm.cdc` from your own console.

For Azahar, run `.\scripts\build.ps1 -Azahar`. Copy `dist/release/snkrx3ds-game-azahar.3dsx` to `%APPDATA%/Azahar/sdmc/snkrx3ds-game.3dsx` and open that copy.

## Project layout

- `port/` and `native/` contain the Lua port and the C++ runtime extension.
- `scripts/`, `tests/`, and `diagnostics/` contain build tools and checks.
- `experiments/` holds earlier prototypes. Alternate builds go in `dist/variants/`.

The build includes the original code license. Original assets have their own terms. [Upstream licensing](https://github.com/a327ex/SNKRX/blob/6b93a64d694d59472375467648868ae4521d6706/README.md#license)

[Developer notes](platform-architecture.md)
