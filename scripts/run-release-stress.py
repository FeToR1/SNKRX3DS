"""Exercise the ordinary production loop with isolated combat fixtures.

The injected fixture purchases real heroes and replenishes enemies/HP only.
No custom run loop, statistical profiler, virtual clock or physics changes.
"""
from pathlib import Path
import argparse,csv,hashlib,json,os,re,shutil,subprocess
root=Path(__file__).resolve().parent.parent
p=argparse.ArgumentParser()
p.add_argument('case')
p.add_argument('--game',type=Path,required=True)
p.add_argument('--runtime',type=Path,default=root/'.tools/lovepotion-luajit-build/lovepotion.3dsx')
p.add_argument('--enemies',type=int,default=16)
p.add_argument('--frames',type=int,default=300)
p.add_argument('--roster',choices=('classic','colors','projectiles'),default='colors')
p.add_argument('--level',type=int,choices=(1,3),default=1)
p.add_argument('--arena-level',type=int,choices=(1,2,3),default=1)
p.add_argument('--steps',type=int,default=0)
p.add_argument('--output-root',type=Path,default=Path('docs/performance/perf-05'))
a=p.parse_args()
sd=Path(os.environ['APPDATA'])/'Azahar/sdmc'
settings_path=sd.parent/'config/qt-config.ini'; settings=settings_path.read_bytes()
for key,value in [('cpu_clock_percentage','100'),('frame_limit','100'),('resolution_factor','1'),('is_new_3ds','true')]:
    assert re.search(r'^'+key+'='+value+r'\r?$',settings.decode(),re.M),key
assert (root/a.output_root).resolve().is_relative_to((root/'docs').resolve())
dest=root/a.output_root/a.case
assert dest.resolve().is_relative_to((root/a.output_root).resolve())
dest.mkdir(exist_ok=True)
try:
    subprocess.run(['powershell','-NoProfile','-File',str(root/'scripts/benchmark-game.ps1'),
      '-GameArchive',str(a.game),'-RuntimePath',str(a.runtime),'-Native','-Wait','-Metrics',
      '-Enemies',str(a.enemies),'-Heroes','4','-Frames',str(a.frames),'-Roster',a.roster,
      '-UnitLevel',str(a.level),'-ArenaLevel',str(a.arena_level),'-Steps',str(a.steps),'-TimeoutMinutes','10'],check=True,cwd=root)
    save=sd/'save/snkrx3ds-benchmark'
    for name in ('benchmark.txt','frame-metrics.txt','frame-metrics.csv','boot-status.txt'):
        shutil.copy2(save/name,dest/name)
    payload=root/'.tools/snkrx3ds-benchmark.love'
    # Retain the exact injected sources for replay, without duplicating all assets.
    from zipfile import ZipFile
    with ZipFile(payload) as z:
        for name in ('benchmark.lua','main.lua','port_config.lua','metrics.lua','perf6.lua','perf6_config.lua'):
            if name not in z.namelist(): continue
            (dest/name).write_bytes(z.read(name))
    rows=[r for r in csv.DictReader((dest/'frame-metrics.csv').open()) if r['phase']=='arena-enemies']
    if not a.steps:assert len(rows)>=a.frames-2
    total=lambda key:sum(float(r[key]) for r in rows)
    mean=lambda key:total(key)/len(rows)
    steps=total('steps'); elapsed=total('frame_ms')
    if a.steps:assert a.steps<=steps<=a.steps+5,(a.steps,steps)
    summary={'frames':len(rows),'fps':1000*len(rows)/elapsed,'update_ms_per_step':total('update_ms')/steps,
      'steps_per_present':steps/len(rows),'draw_ms':mean('draw_ms'),'physics_ms_per_step':total('physics_ms')/steps,
      'debt_end_ms':float(rows[-1]['simulation_debt_ms']),'debt_max_ms':max(float(r['simulation_debt_ms']) for r in rows),
      'enemies_min':min(float(r['enemies']) for r in rows),'enemies_max':max(float(r['enemies']) for r in rows),
      'projectiles_max':max(float(r['projectiles']) for r in rows),'heap_start_mb':float(rows[0]['lua_mb']),
      'heap_end_mb':float(rows[-1]['lua_mb']),'heap_max_mb':max(float(r['lua_mb']) for r in rows),'elapsed_seconds':elapsed/1000,
      'steps':steps,'simulation_seconds':steps/60,'simulation_speed':steps/60/(elapsed/1000),
      'objects_mean':mean('objects'),'objects_max':max(float(r['objects']) for r in rows),
      'effects_max':max(float(r['effects']) for r in rows)}
    (dest/'summary.json').write_text(json.dumps(summary,indent=2)+'\n')
    manifest={k:str(v) if isinstance(v,Path) else v for k,v in vars(a).items()}
    for name,path in [('game',a.game),('runtime',a.runtime),('payload',payload)]:
        manifest[name+'_sha256']=hashlib.sha256(path.read_bytes()).hexdigest()
    manifest['settings_sha256']=hashlib.sha256(settings).hexdigest()
    manifest['source_commit']=subprocess.check_output(['git','rev-parse','HEAD'],cwd=root,text=True).strip()
    manifest['clock']='emulated guest wall time; host FPS not independently recorded in stock-loop metrics'
    (dest/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
    print(json.dumps(summary),flush=True)
finally:
    settings_path.write_bytes(settings)
