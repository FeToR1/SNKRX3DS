"""Summarize emulated/host clocks and the cost of equal simulation work."""
import csv
import json
import statistics
from pathlib import Path
root=Path(__file__).resolve().parent.parent
summaries={}
for path in sorted((root/'docs/performance/perf-05').glob('*/diagnostic.csv')):
    rows=[{k:float(v) for k,v in r.items()} for r in csv.DictReader(path.open())]
    g=sum(r['guest_ms'] for r in rows); h=sum(r['host_ms'] for r in rows)
    steps=sum(r['steps'] for r in rows); updates=sum(r['update_ms'] for r in rows)
    mean=lambda key:statistics.mean(r[key] for r in rows)
    frame=sorted(r['guest_ms'] for r in rows)
    data={'frames':len(rows),'steps':steps,'guest_ms':g,'host_ms':h,
          'guest_fps':1000*len(rows)/g,'host_fps':1000*len(rows)/h if h>0 else None,
          'emulation_speed':g/h if h>0 else None,'mean_frame_ms':mean('guest_ms'),
          'p95_frame_ms':frame[int(.95*(len(frame)-1))],
          'update_ms_per_step':updates/steps if steps else None,
          'steps_per_present':steps/len(rows),'draw_ms_per_present':mean('draw_ms'),
          'present_ms':mean('present_ms'),'physics_ms_per_step':sum(r['physics_ms'] for r in rows)/steps if steps else None,
          'end_simulation_ms':rows[-1]['simulation_ms'],'end_debt_ms':rows[-1]['debt_ms'],
          'mean_enemies':mean('enemies'),'mean_objects':mean('objects')}
    if 'graphics_wait_ms' in rows[0]:
        data['graphics_wait_ms_per_present']=mean('graphics_wait_ms')
        for key in ('native_physics_ms','callback_ms','destroy_ms'):
            data[key+'_per_step']=sum(r[key] for r in rows)/steps if steps else None
        for key in ('draw_calls','vertices'): data['mean_'+key]=mean(key)
    data['game_speed']=data['end_simulation_ms']/g if steps else None
    manifest=json.loads((path.parent/'manifest.json').read_text())
    data['policy']=manifest['policy']; data['virtual_clock']=manifest.get('virtual_clock',False)
    summaries[path.parent.name]=data
    print(path.parent.name, 'FPS',round(data['guest_fps'],2),'host',round(data['host_fps'],2) if data['host_fps'] else '-',
          'step',round(data['update_ms_per_step'],3) if steps else '-', 'steps/present',round(data['steps_per_present'],2),
          'draw',round(data['draw_ms_per_present'],3),'debt',round(data['end_debt_ms'],2))
(root/'docs/performance/perf-05/summary.json').write_text(json.dumps(summaries,indent=2)+'\n')
