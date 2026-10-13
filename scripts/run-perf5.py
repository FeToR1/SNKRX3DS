"""Build/run one isolated PERF5 diagnostic; never touch the physical SD card."""
import argparse
import ctypes
from ctypes import wintypes
import hashlib
import json
import os
import re
from pathlib import Path
import subprocess
import time
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED

p=argparse.ArgumentParser()
p.add_argument('case')
p.add_argument('--runtime',choices=('official','control','current'),default='current')
p.add_argument('--game',type=Path)
p.add_argument('--native',action='store_true')
p.add_argument('--mode',choices=('empty','one-screen','shapes','text','sprites','particles'),default='empty')
p.add_argument('--isolate',choices=('none','static','updates','graphics','physics','effects','timers','steering'),default='none')
p.add_argument('--policy',choices=('one','real'),default='one')
p.add_argument('--no-sleep',action='store_true')
p.add_argument('--enemies',type=int,default=8)
p.add_argument('--steps',type=int,default=240)
p.add_argument('--frames',type=int,default=240)
p.add_argument('--primitives',type=int,default=0)
p.add_argument('--profile',choices=('none','sample','calls'),default='none')
p.add_argument('--interval',type=int,default=5000)
p.add_argument('--probe',action='store_true')
p.add_argument('--virtual-clock',action='store_true')
p.add_argument('--ordered-triggers',action='store_true',help='Test-only canonical trigger traversal for cross-process equivalence; not release timing')
p.add_argument('--early-frame',action='store_true')
p.add_argument('--particles',action='store_true')
p.add_argument('--particle-values',action='store_true')
p.add_argument('--dense-separation',action='store_true')
p.add_argument('--verify-dense',action='store_true')
p.add_argument('--scopes',action='store_true')
p.add_argument('--time-profile',action='store_true')
p.add_argument('--grid-threshold',type=int,default=40)
p.add_argument('--reuse-grid',action='store_true')
p.add_argument('--finite-steering',action='store_true')
p.add_argument('--lua-math',action='store_true',help='Keep native UID, use Lua table math')
p.add_argument('--runtime-path',type=Path)
p.add_argument('--output-root',type=Path,default=Path('docs/performance/perf-05'))
a=p.parse_args()
root=Path(__file__).resolve().parent.parent
sd=Path(os.environ['APPDATA'])/'Azahar/sdmc'
save=sd/'save/snkrx3ds-perf5'
save.mkdir(parents=True,exist_ok=True)
assert (root/a.output_root).resolve().is_relative_to((root/'docs').resolve())
dest=root/a.output_root/a.case
assert dest.resolve().is_relative_to((root/a.output_root).resolve())
dest.mkdir(parents=True,exist_ok=True)
runtime=root/{'official':'.tools/lovepotion-3.0.2/lovepotion.3dsx',
              'control':'.tools/perf4-control/runtime.3dsx','current':'.tools/lovepotion-build/lovepotion.3dsx'}[a.runtime]
if a.runtime_path: runtime=a.runtime_path
pid_file=root/'.tools/benchmark-test.pid'
if pid_file.exists():
    kernel=ctypes.WinDLL('kernel32')
    kernel.OpenProcess.argtypes=[wintypes.DWORD,wintypes.BOOL,wintypes.DWORD]
    kernel.OpenProcess.restype=wintypes.HANDLE
    kernel.GetExitCodeProcess.argtypes=[wintypes.HANDLE,ctypes.POINTER(wintypes.DWORD)]
    kernel.CloseHandle.argtypes=[wintypes.HANDLE]
    kernel.QueryFullProcessImageNameW.argtypes=[wintypes.HANDLE,wintypes.DWORD,wintypes.LPWSTR,ctypes.POINTER(wintypes.DWORD)]
    handle=kernel.OpenProcess(0x1000,False,int(pid_file.read_text()))
    if handle:
        code=wintypes.DWORD(); kernel.GetExitCodeProcess(handle,ctypes.byref(code))
        path=ctypes.create_unicode_buffer(32768); size=wintypes.DWORD(len(path))
        known=kernel.QueryFullProcessImageNameW(handle,0,path,ctypes.byref(size))
        kernel.CloseHandle(handle)
        if code.value==259 and known and Path(path.value).name.lower()=='azahar.exe':
            raise RuntimeError('An earlier benchmark is still running')
patched=root/'.tools/perf5-runtime.3dsx'
subprocess.run(['powershell','-NoProfile','-File',str(root/'scripts/patch-lovepotion-azahar.ps1'),
               '-InputPath',str(runtime),'-OutputPath',str(patched),'-ApplicationPath','sdmc:/snkrx3ds-perf5.3dsx'],check=True,capture_output=True)
config=f"return {{game={str(bool(a.game)).lower()}, mode='{a.mode}',policy='{a.policy}',isolate='{a.isolate}',sleep={str(not a.no_sleep).lower()},enemies={a.enemies},steps={a.steps},frames={a.frames},primitives={a.primitives},profile='{a.profile}',interval={a.interval}}}\n"
payload=root/'.tools/perf5.love'
config=config.replace('return {','return {probe='+str(a.probe).lower()+',',1)
config=config.replace('return {','return {virtualClock='+str(a.virtual_clock).lower()+',',1)
config=config.replace('return {','return {orderedTriggers='+str(a.ordered_triggers).lower()+',',1)
config=config.replace('return {','return {earlyFrame='+str(a.early_frame).lower()+',',1)
config=config.replace('return {','return {particles='+str(a.particles).lower()+',',1)
config=config.replace('return {','return {particleValues='+str(a.particle_values).lower()+',',1)
config=config.replace('return {','return {denseSeparation='+str(a.dense_separation).lower()+',',1)
config=config.replace('return {','return {verifyDense='+str(a.verify_dense).lower()+',',1)
config=config.replace('return {','return {scopes='+str(a.scopes).lower()+',',1)
config=config.replace('return {','return {timeProfile='+str(a.time_profile).lower()+',',1)
overrides={}
with ZipFile(payload,'w',ZIP_DEFLATED) as z:
    def write(name,data):
        info=ZipInfo(name,(1980,1,1,0,0,0)); info.compress_type=ZIP_DEFLATED
        z.writestr(info,data)
    if a.game:
        with ZipFile(a.game) as original:
            for name in original.namelist():
                data=original.read(name)
                if name=='conf.lua': data=data.replace(b'snkrx3ds-original',b'snkrx3ds-perf5')
                if name=='main.lua': data=b'SNKRX_BENCHMARK=true\n'+data.replace(b'Random()',b'Random(327)')+b"\nrequire('diagnostic')\n"
                if name=='port_config.lua': data=data.replace(b'native = true',b'native = '+str(a.native).lower().encode())
                if name=='port_config.lua' and a.lua_math and b'native_math' not in data:
                    data=data.replace(b'native = true',b'native = true, native_math = false')
                if name=='enemy_grid.lua':
                    if a.reuse_grid: data=(root/'diagnostics/enemy_grid_reuse.lua').read_bytes()
                    assert data.count(b'count < 40')==1
                    data=data.replace(b'count < 40',f'count < {a.grid_threshold}'.encode())
                if name=='optimizations.lua' and (a.finite_steering or a.lua_math):
                    data=(root/'port/optimizations.lua').read_bytes(); overrides[name]=data
                if name=='enemy_grid.lua' and (a.reuse_grid or a.grid_threshold!=40): overrides[name]=data
                write(name,data)
    else:
        write('conf.lua',"function love.conf(t) t.identity='snkrx3ds-perf5'; t.modules.audio=false; t.modules.sound=false end\n")
        write('main.lua',"require('diagnostic')\n")
    write('diagnostic.lua',(root/'diagnostics/loop.lua').read_bytes())
    write('particle_prototype.lua',(root/'diagnostics/particles.lua').read_bytes())
    write('separation_prototype.lua',(root/'diagnostics/separation.lua').read_bytes())
    write('scope_prototype.lua',(root/'diagnostics/scopes.lua').read_bytes())
    write('time_prototype.lua',(root/'diagnostics/time_profile.lua').read_bytes())
    if not a.game and a.mode=='sprites': write('diagnostic_texture.t3x',(root/'.tools/game-textures/icon.t3x').read_bytes())
    write('diagnostic_config.lua',config)
artifact=sd/'snkrx3ds-perf5.3dsx'
artifact.write_bytes(patched.read_bytes()+payload.read_bytes())
(dest/'harness.lua').write_bytes((root/'diagnostics/loop.lua').read_bytes())
(dest/'diagnostic_config.lua').write_text(config)
for name,data in overrides.items(): (dest/name).write_bytes(data)
for name in ('particles.lua','separation.lua','scopes.lua','time_profile.lua'):
    (dest/name).write_bytes((root/'diagnostics'/name).read_bytes())
if a.game:
    with ZipFile(a.game) as source:
        for name in ('perf6.lua','perf6_config.lua'):
            if name in source.namelist(): (dest/name).write_bytes(source.read(name))
status=save/'diagnostic.txt'
status.write_text('starting\n')
startup=subprocess.STARTUPINFO(); startup.dwFlags|=subprocess.STARTF_USESHOWWINDOW; startup.wShowWindow=0
config_path=sd.parent/'config/qt-config.ini'
settings=config_path.read_bytes()
for key,value in [('cpu_clock_percentage','100'),('frame_limit','100'),('resolution_factor','1'),('is_new_3ds','true')]:
    assert re.search(r'^'+key+'='+value+r'\r?$',settings.decode(),re.M), 'Unexpected emulator setting: '+key
manifest=vars(a).copy(); manifest['game']=str(a.game) if a.game else None
manifest['output_root']=str(a.output_root)
manifest['runtime_path']=str(a.runtime_path) if a.runtime_path else None
manifest.update(runtime_sha256=hashlib.sha256(runtime.read_bytes()).hexdigest(),payload_sha256=hashlib.sha256(payload.read_bytes()).hexdigest(),settings_sha256=hashlib.sha256(settings).hexdigest())
if a.game: manifest['game_sha256']=hashlib.sha256(a.game.read_bytes()).hexdigest()
manifest['source_commit']=subprocess.check_output(['git','rev-parse','HEAD'],cwd=root,text=True).strip()
for metadata in (root/'.tools').glob('*build.json'):
    try: build=json.loads(metadata.read_text(encoding='utf-8-sig'))
    except (ValueError,UnicodeError): continue
    if str(build.get('binary_sha256','')).lower()==manifest['runtime_sha256']:
        (dest/'runtime-build.json').write_bytes(metadata.read_bytes()); break
proc=subprocess.Popen([r'D:\Applications\Azahar\azahar.exe',str(artifact)],startupinfo=startup)
pid_file.write_text(str(proc.pid))
begin=None
try:
    deadline=time.monotonic()+360
    while time.monotonic()<deadline:
        text=status.read_text()
        if text.startswith('failed'): raise RuntimeError(text)
        if text.startswith('measuring') and begin is None: begin=time.perf_counter()
        if text.startswith('complete'):
            manifest['host_poll_seconds']=time.perf_counter()-begin if begin else None
            for name in ('diagnostic.csv','diagnostic.txt'):
                (dest/name).write_bytes((save/name).read_bytes())
            if a.dense_separation:
                (dest/'dense-correctness.txt').write_bytes((save/'dense-correctness.txt').read_bytes())
            if a.scopes: (dest/'scopes.csv').write_bytes((save/'scopes.csv').read_bytes())
            if a.time_profile:
                for name in ('time-profile.csv','time-profile.txt'): (dest/name).write_bytes((save/name).read_bytes())
            if a.profile!='none':
                for name in ('call-profile.csv','call-edges.csv','profile-overhead.txt'):
                    (dest/name).write_bytes((save/name).read_bytes())
            (dest/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
            print(text,flush=True); break
        if proc.poll() is not None: raise RuntimeError('Emulator exited before diagnostic completion')
        time.sleep(.1)
    else: raise TimeoutError('PERF5 diagnostic timed out')
finally:
    if proc.poll() is None: proc.kill(); proc.wait(timeout=10)
    config_path.write_bytes(settings)
