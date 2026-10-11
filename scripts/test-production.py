"""Exercise the unmodified production ZIP through Azahar's Windows keyboard input.

Uses the emulator's existing saved party, without test HP or fixed seeds. Backs
up/restores its run/state files. No physical SD-card files are accessed.
"""
import ctypes
from ctypes import wintypes
import json
import os
from pathlib import Path
import shutil
import subprocess
import time
from zipfile import ZipFile

root = Path(__file__).resolve().parent.parent
sd = Path(os.environ['APPDATA']) / 'Azahar/sdmc'
save = sd / 'save/snkrx3ds-original'
artifact = root / 'dist/snkrx3ds-game-azahar.3dsx'
with ZipFile(artifact) as archive:
    assert 'benchmark.lua' not in archive.namelist()
    assert b'Random(327)' not in archive.read('main.lua')
assert not (save / 'metrics.enabled').exists() and not (save / 'profile.enabled').exists()
backup = root / '.tools/production-smoke-backup' / time.strftime('%Y%m%d-%H%M%S')
backup.mkdir(parents=True)
for name in ('run_v4.txt', 'state.txt'):
    if (save / name).exists(): shutil.copy2(save / name, backup / name)
shutil.copy2(artifact, sd / 'snkrx3ds-game.3dsx')
user32 = ctypes.WinDLL('user32', use_last_error=True)
user32.PostMessageW.argtypes = [wintypes.HWND, wintypes.UINT, wintypes.WPARAM, wintypes.LPARAM]
user32.GetWindowThreadProcessId.argtypes = [wintypes.HWND, ctypes.POINTER(wintypes.DWORD)]
user32.GetWindowTextW.argtypes = [wintypes.HWND, wintypes.LPWSTR, ctypes.c_int]
user32.GetWindowRect.argtypes = [wintypes.HWND, ctypes.POINTER(wintypes.RECT)]
callback_type = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
user32.EnumWindows.argtypes = [callback_type, wintypes.LPARAM]
user32.EnumChildWindows.argtypes = [wintypes.HWND, callback_type, wintypes.LPARAM]
startup = subprocess.STARTUPINFO(); startup.dwFlags |= subprocess.STARTF_USESHOWWINDOW; startup.wShowWindow = 0
process = subprocess.Popen([r'D:\Applications\Azahar\azahar.exe', str(sd / 'snkrx3ds-game.3dsx')], startupinfo=startup)
windows = []
def discover():
    windows.clear()
    @callback_type
    def collect(hwnd, _):
        pid = wintypes.DWORD(); user32.GetWindowThreadProcessId(hwnd, ctypes.byref(pid))
        if pid.value == process.pid:
            title = ctypes.create_unicode_buffer(256); user32.GetWindowTextW(hwnd, title, 256)
            rect = wintypes.RECT(); user32.GetWindowRect(hwnd, ctypes.byref(rect))
            windows.append({'handle': int(hwnd), 'title': title.value, 'width': rect.right-rect.left, 'height': rect.bottom-rect.top})
        return True
    user32.EnumWindows(collect, 0)
    for window in list(windows): user32.EnumChildWindows(window['handle'], collect, 0)
    windows[:] = list({w['handle']: w for w in windows}.values())
def key(code, seconds=.15):
    targets = [w['handle'] for w in windows if w['width'] > 200 and w['height'] > 150]
    assert targets, 'No Azahar input window'
    scan = user32.MapVirtualKeyW(code, 0)
    for hwnd in targets: user32.PostMessageW(hwnd, 0x100, code, 1 | (scan << 16))
    time.sleep(seconds)
    for hwnd in targets: user32.PostMessageW(hwnd, 0x101, code, 1 | (scan << 16) | (3 << 30))
    time.sleep(.2)
try:
    time.sleep(15); discover()
    key(65); time.sleep(5)  # A: continue saved run.
    for _ in range(20): key(72, .06)  # D-pad right H: clamp focus to Options.
    key(70); key(65); time.sleep(10)  # D-pad left F: GO; confirm A.
    key(70, 2); key(72, 2)  # Ordinary original steering, without HP protection.
    key(83); time.sleep(2); key(83); time.sleep(2)  # B/S: pause and resume.
    key(78); time.sleep(3)  # SELECT/N: ordinary love.quit callback.
    report = (save / 'boot-status.txt').read_text()
    assert report.startswith('quit') and 'ready=true' in report and 'top=true' in report and 'bottom=true' in report, report
    assert 'state=arena' in report, 'Production keyboard sequence did not enter the arena:\n' + report
    output = root / 'docs/test-results/production-smoke.txt'
    output.write_text('PASS: ordinary production archive; saved run, real keyboard GO/steering/pause/resume/quit; no benchmark, fixed seed or protected HP.\n' + report, encoding='utf8')
    (root / '.tools/production-windows.json').write_text(json.dumps(windows, indent=2), encoding='utf8')
    print(output.read_text())
finally:
    if process.poll() is None: process.kill()
    process.wait(timeout=10)
    for name in ('run_v4.txt', 'state.txt'):
        if (backup / name).exists(): shutil.copy2(backup / name, save / name)
        elif (save / name).exists(): (save / name).unlink()
