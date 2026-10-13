"""Run the standalone Citro2D diagnostic on Azahar's virtual SD only."""
from pathlib import Path
import os,json,hashlib,subprocess,time,re,shutil
root=Path(__file__).resolve().parent.parent
sd=Path(os.environ['APPDATA'])/'Azahar/sdmc'
folder=sd/'snkrx3ds-perf5'; folder.mkdir(exist_ok=True)
dest=root/'docs/performance/perf-05/native-current'; dest.mkdir(exist_ok=True)
config=sd.parent/'config/qt-config.ini'; settings=config.read_bytes()
for key,value in [('cpu_clock_percentage','100'),('frame_limit','100'),('resolution_factor','1'),('is_new_3ds','true')]:
    assert re.search(r'^'+key+'='+value+r'\r?$',settings.decode(),re.M),key
pid_file=root/'.tools/benchmark-test.pid'
if pid_file.exists():
    check=subprocess.run(['powershell','-NoProfile','-Command',"$p=Get-Process -Id "+str(int(pid_file.read_text()))+" -ErrorAction SilentlyContinue; if ($p -and -not $p.HasExited -and $p.ProcessName -eq 'azahar') { exit 1 }; exit 0"],capture_output=True)
    assert check.returncode==0,'A benchmark is still running'
binary=root/'.tools/perf5-native-build/perf5_native.3dsx'
shutil.copy2(binary,folder/'native.3dsx')
status=folder/'native-status.txt'; status.write_text('starting')
startup=subprocess.STARTUPINFO(); startup.dwFlags|=subprocess.STARTF_USESHOWWINDOW; startup.wShowWindow=0
proc=subprocess.Popen([r'D:\Applications\Azahar\azahar.exe',str(folder/'native.3dsx')],startupinfo=startup)
pid_file.write_text(str(proc.pid))
try:
    deadline=time.monotonic()+90
    while time.monotonic()<deadline:
        if status.read_text().startswith('complete'):
            shutil.copy2(folder/'native.csv',dest/'native.csv')
            (dest/'main.c').write_bytes((root/'diagnostics/native/main.c').read_bytes())
            (dest/'manifest.json').write_text(json.dumps({'runtime_sha256':hashlib.sha256(binary.read_bytes()).hexdigest(),'settings_sha256':hashlib.sha256(settings).hexdigest(),'steps_per_mode':180,'warmup':30,'cpu':100,'new_3ds':True},indent=2))
            print('PASS: standalone native framebuffer/geometry/text/sprites/particles',flush=True); break
        if proc.poll() is not None: raise RuntimeError('Native diagnostic exited before export')
        time.sleep(.1)
    else: raise TimeoutError('Native diagnostic timed out')
finally:
    if proc.poll() is None: proc.kill(); proc.wait(timeout=10)
    config.write_bytes(settings)
