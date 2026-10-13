"""Isolated equivalent-work architecture test, with image and state checks."""
from pathlib import Path
import argparse,os,subprocess,shutil,hashlib,json,re
root=Path(__file__).resolve().parent.parent
p=argparse.ArgumentParser();p.add_argument('mode',choices=('none','objects','graphics','batch','both','both-batch'));p.add_argument('--repeat',type=int,default=1);a=p.parse_args()
sd=Path(os.environ['APPDATA'])/'Azahar/sdmc'
settings=(sd.parent/'config/qt-config.ini').read_bytes()
for k,v in [('cpu_clock_percentage','100'),('frame_limit','100'),('resolution_factor','1'),('is_new_3ds','true')]:
 assert re.search('^'+k+'='+v+r'\r?$',settings.decode(),re.M),k
game=root/'.tools'/f'perf6-{a.mode}-new.love';runtime=root/'.tools/perf6-candidate.3dsx'
subprocess.run(['powershell','-NoProfile','-File',str(root/'scripts/benchmark-game.ps1'),'-GameArchive',str(game),'-RuntimePath',str(runtime),'-Native','-Scenario','perf6-mass','-Wait','-TimeoutMinutes','4'],check=True,cwd=root)
dest=root/'docs/performance/perf-06'/f'mass-{a.mode}-r{a.repeat}';dest.mkdir(exist_ok=True)
for n in ('benchmark.txt','mass.json','mass-top.bgr','mass-bottom.bgr','mass-top.size','mass-bottom.size'):
 shutil.copy2(sd/'save/snkrx3ds-benchmark'/n,dest/n)
(dest/'test.lua').write_bytes((root/'tests/azahar-perf6-mass.lua').read_bytes())
(dest/'prototype.lua').write_bytes((root/'port/perf6.lua').read_bytes())
result=json.loads((dest/'mass.json').read_text());assert result['count']==256 and result['steps']==240
manifest={**vars(a),'runtime_sha256':hashlib.sha256(runtime.read_bytes()).hexdigest(),'game_sha256':hashlib.sha256(game.read_bytes()).hexdigest(),'settings_sha256':hashlib.sha256(settings).hexdigest(),'images':{n:hashlib.sha256((dest/n).read_bytes()).hexdigest() for n in ('mass-top.bgr','mass-bottom.bgr')}}
(dest/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n');print(json.dumps(result),flush=True)
