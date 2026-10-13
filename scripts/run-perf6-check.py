from pathlib import Path
import argparse,os,subprocess,shutil,hashlib,json
root=Path(__file__).resolve().parent.parent
p=argparse.ArgumentParser();p.add_argument('mode',choices=('none','objects','graphics','both','batch','both-batch'));a=p.parse_args()
subprocess.run(['python',str(root/'scripts/make-perf6.py'),'--mode',a.mode],check=True,cwd=root)
subprocess.run(['powershell','-NoProfile','-File',str(root/'scripts/benchmark-game.ps1'),'-GameArchive',str(root/'.tools'/f'perf6-{a.mode}-new.love'),'-RuntimePath',str(root/'.tools/lovepotion-luajit-build/lovepotion.3dsx'),'-Native','-Scenario','perf6','-Wait','-TimeoutMinutes','3'],check=True,cwd=root)
dest=root/'docs/performance/perf-06'/('check-'+a.mode);dest.mkdir(exist_ok=True)
save=Path(os.environ['APPDATA'])/'Azahar/sdmc/save/snkrx3ds-benchmark'
for name in ['benchmark.txt','perf6-top.bgr','perf6-top.size','perf6-bottom.bgr','perf6-bottom.size']:
 shutil.copy2(save/name,dest/name)
(dest/'test.lua').write_bytes((root/'tests/azahar-perf6.lua').read_bytes())
(dest/'prototype.lua').write_bytes((root/'port/perf6.lua').read_bytes())
manifest={'runtime_sha256':hashlib.sha256((root/'.tools/lovepotion-luajit-build/lovepotion.3dsx').read_bytes()).hexdigest(),'mode':a.mode,'images':{n:hashlib.sha256((dest/n).read_bytes()).hexdigest() for n in ['perf6-top.bgr','perf6-bottom.bgr']}}
(dest/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
print(json.dumps(manifest),flush=True)
