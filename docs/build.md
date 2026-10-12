# Сборка SNKRX3DS на Windows

Нужны Git, Python в `PATH`, 7-Zip в `C:\Program Files\7-Zip` и devkitPro в `C:\devkitPro`. Установи пакеты из оболочки MSYS2 devkitPro:

```sh
pacman -S --needed 3ds-dev cmake git patch python pkgconf \
  3ds-liblua51 3ds-physfs 3ds-box2d 3ds-lz4 3ds-curl \
  3ds-libjpeg-turbo 3ds-libpng 3ds-libvorbisidec 3ds-libogg 3ds-libmodplug
```

В PowerShell из корня проекта:

```powershell
git submodule update --init --recursive
.\scripts\build-native.ps1
.\scripts\build-lua.ps1 -Original -Native
```

Первый запуск `build-native.ps1` загружает закреплённые версии LÖVE Potion и LuaJIT. `build-lua.ps1` упаковывает оригинальный код и ресурсы из сабмодуля. Лицензия кода SNKRX включается в сборку. У оригинальных ресурсов есть свои условия распространения. [Лицензия и README SNKRX](https://github.com/a327ex/SNKRX/tree/6b93a64d694d59472375467648868ae4521d6706#license)

Распакуй `dist/snkrx3ds-game-sd.zip` в корень SD-карты и запусти игру через Homebrew Launcher. Для Azahar добавь `-Azahar` к команде упаковки, скопируй `dist/snkrx3ds-game-azahar.3dsx` в `%APPDATA%/Azahar/sdmc/snkrx3ds-game.3dsx` и открой этот файл в эмуляторе.

В меню работают сенсорный экран и крестовина. В бою поворачивай стиком или крестовиной. `A` подтверждает выбор, `B` открывает паузу или возвращает назад.

## Структура

- `port/` — адаптация SNKRX и интерфейс двух экранов.
- `native/` — расширение LÖVE Potion на C++.
- `scripts/` — сборка, патчи и запуск проверок.
- `tests/`, `diagnostics/` — тесты и профилирование.
- `experiments/` — ранняя libctru-демонстрация, Lua-прототип и обёртка оригинала для Windows.
- `upstream/SNKRX/` — закреплённый сабмодуль оригинала.

Готовые сборки всех вариантов остаются в игнорируемом `dist/`. Вариант с прежним интерфейсом собирается через `-UI Legacy -OutputName snkrx3ds-game-legacy`. Детали тестовых сборок и замеров есть в [отчёте PERF6](perf6-report.md). [Заметки по макетам](design/README.md).

Libctru-демонстрация собирается командой `make` из `experiments/bootstrap/` в оболочке devkitPro. `scripts/build-lua.ps1` без `-Original` упаковывает Lua-прототип. `scripts/build-windows.ps1` собирает оригинал для ПК.
