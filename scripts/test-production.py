"""Check ordinary production startup in Azahar, without injected game fixtures.

This is a startup test only. Gameplay controls are covered separately by native
integration tests; hidden-window Windows input automation was unreliable.
Only the launched process is stopped. Run/state files and emulator settings
are backed up and restored. The physical SD card is never accessed.
"""
import ctypes
from ctypes import wintypes
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import time
import argparse
from zipfile import ZipFile

root = Path(__file__).resolve().parent.parent
p=argparse.ArgumentParser()
p.add_argument('--artifact',type=Path,default=root/'dist/release/snkrx3ds-game-azahar.3dsx')
p.add_argument('--output',type=Path,default=root/'docs/test-results/production-smoke.txt')
a=p.parse_args()
pid_file = root / '.tools/benchmark-test.pid'
if pid_file.exists():
    kernel = ctypes.WinDLL('kernel32', use_last_error=True)
    kernel.OpenProcess.argtypes = [wintypes.DWORD, wintypes.BOOL, wintypes.DWORD]
    kernel.OpenProcess.restype = wintypes.HANDLE
    kernel.GetExitCodeProcess.argtypes = [wintypes.HANDLE, ctypes.POINTER(wintypes.DWORD)]
    kernel.CloseHandle.argtypes = [wintypes.HANDLE]
    kernel.QueryFullProcessImageNameW.argtypes=[wintypes.HANDLE,wintypes.DWORD,wintypes.LPWSTR,ctypes.POINTER(wintypes.DWORD)]
    handle = kernel.OpenProcess(0x1000, False, int(pid_file.read_text()))
    if handle:
        code = wintypes.DWORD()
        kernel.GetExitCodeProcess(handle, ctypes.byref(code))
        exe=ctypes.create_unicode_buffer(32768); size=wintypes.DWORD(len(exe))
        known=kernel.QueryFullProcessImageNameW(handle,0,exe,ctypes.byref(size))
        kernel.CloseHandle(handle)
        assert not(code.value==259 and known and Path(exe.value).name.lower()=='azahar.exe'), 'Wait for the benchmark before checking production'

sd = Path(os.environ['APPDATA']) / 'Azahar/sdmc'
save = sd / 'save/snkrx3ds-original'
config = sd.parent / 'config/qt-config.ini'
artifact = a.artifact
with ZipFile(artifact) as archive:
    assert 'benchmark.lua' not in archive.namelist()
    assert b'Random(327)' not in archive.read('main.lua')
assert not (save / 'metrics.enabled').exists()
assert not (save / 'profile.enabled').exists()
backup = root / '.tools/production-smoke-backup' / time.strftime('%Y%m%d-%H%M%S')
backup.mkdir(parents=True)
original_config = config.read_bytes()
shutil.copy2(config, backup / 'qt-config.ini')
for name in ('run_v4.txt', 'state.txt'):
    if (save / name).exists():
        shutil.copy2(save / name, backup / name)
shutil.copy2(artifact, sd / 'snkrx3ds-game.3dsx')
status_path = save / 'boot-status.txt'
if status_path.exists():
    shutil.copy2(status_path, backup / 'boot-status.txt')
    status_path.unlink()
startup = subprocess.STARTUPINFO()
startup.dwFlags |= subprocess.STARTF_USESHOWWINDOW
startup.wShowWindow = 0
process = None
try:
    process = subprocess.Popen([
        r'D:\Applications\Azahar\azahar.exe', str(sd / 'snkrx3ds-game.3dsx')
    ], startupinfo=startup)
    deadline = time.monotonic() + 30
    report = ''
    while time.monotonic() < deadline:
        assert process.poll() is None, 'Emulator exited during startup'
        time.sleep(1)
        if status_path.exists():
            report = status_path.read_text()
            assert not report.startswith('failed'), report
    assert report.startswith('drawing'), report
    assert all(value in report for value in ('ready=true', 'top=true', 'bottom=true', 'state=mainmenu')), report
    output = a.output
    output.write_text(
        'PASS: ordinary unchanged production archive reached main menu and drew both screens; '
        'emulator stayed alive for 30 seconds. No benchmark, fixed seed, protected HP, or profiler.\n'
        'Scope: startup only; hidden-window keyboard/movie automation was unreliable. '
        'Interactive gameplay is tested separately through native integration handlers.\n'
        'Production emulator artifact SHA256: ' + hashlib.sha256(artifact.read_bytes()).hexdigest() + '\n'
        + report.rstrip() + '\n', encoding='utf8')
    print(output.read_text(), flush=True)
finally:
    if process and process.poll() is None:
        process.kill()
        process.wait(timeout=10)
    config.write_bytes(original_config)
    for name in ('run_v4.txt', 'state.txt'):
        if (backup / name).exists():
            shutil.copy2(backup / name, save / name)
        elif (save / name).exists():
            (save / name).unlink()
    assert config.read_bytes() == original_config
