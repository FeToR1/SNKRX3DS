"""Raw timing summaries and medians; keep diagnostic and stock clocks separate."""
from pathlib import Path
import csv,json,statistics,collections
root=Path(__file__).resolve().parent.parent/'docs/performance/perf-06'
data={}
for path in sorted(root.glob('*/diagnostic.csv')):
    rows=[{k:float(v) for k,v in r.items()} for r in csv.DictReader(path.open())]
    total=lambda k:sum(r[k] for r in rows)
    mean=lambda k:total(k)/len(rows)
    steps=total('steps');guest=total('guest_ms');host=total('host_ms')
    d={'frames':len(rows),'steps':steps,'guest_fps':1000*len(rows)/guest,
       'host_fps':1000*len(rows)/host if host else None,
       'update_ms_per_step':total('update_ms')/steps,'draw_ms':mean('draw_ms'),
       'debt_end_ms':rows[-1]['debt_ms'],'debt_max_ms':max(r['debt_ms'] for r in rows),
       'simulation_ms':rows[-1]['simulation_ms'],'guest_ms':guest,
       'enemies_mean':mean('enemies'),'objects_mean':mean('objects'),
       'objects_max':max(r['objects'] for r in rows)}
    if 'lua_mb' in rows[0]:d['heap_mean_mb']=mean('lua_mb')
    if 'draw_calls' in rows[0]:
        d.update(draw_calls=mean('draw_calls'),vertices=mean('vertices'),
                 native_physics_ms_per_step=total('native_physics_ms')/steps,
                 callback_ms_per_step=total('callback_ms')/steps)
    manifest=json.loads((path.parent/'manifest.json').read_text())
    d.update(policy=manifest['policy'],virtual_clock=manifest['virtual_clock'],
             ordered_triggers=manifest.get('ordered_triggers',False),
             runtime_sha256=manifest['runtime_sha256'],settings_sha256=manifest['settings_sha256'])
    data[path.parent.name]=d
(root/'summary.json').write_text(json.dumps(data,indent=2)+'\n')
medians={}
for mode in ('none','objects','graphics','batch','both','both-batch'):
    for enemies in (16,32):
        prefix=f'ind-{mode}-{enemies}-r' if mode in ('none','objects','graphics','batch') else f'combined-{mode}-{enemies}-r'
        selected=[v for k,v in data.items() if k.startswith(prefix)]
        if not selected:continue
        assert len({v['runtime_sha256'] for v in selected})==1
        assert len({v['settings_sha256'] for v in selected})==1
        medians[f'{mode}-{enemies}']={'repetitions':len(selected),**{
            k:statistics.median(v[k] for v in selected) for k in
            ('guest_fps','host_fps','update_ms_per_step','draw_ms','objects_mean','debt_end_ms')}}
(root/'medians.json').write_text(json.dumps(medians,indent=2)+'\n')
for name,d in medians.items():print(name,json.dumps(d))
final={}
for mode in ('none','both','both-batch'):
    for enemies in (16,32):
        prefix=f'final-none-{enemies}-r' if mode=='none' else f'combined-{mode}-{enemies}-r'
        rows=[d for name,d in data.items() if name.startswith(prefix)]
        if rows:
            final[f'{mode}-{enemies}']={'runtime_sha256':rows[0]['runtime_sha256'],'repetitions':len(rows),**{
                k:statistics.median(d[k] for d in rows) for k in ('guest_fps','host_fps','update_ms_per_step','draw_ms','debt_end_ms','objects_mean')}}
for enemies in (16,32):
    selected=[d['runtime_sha256'] for name,d in final.items() if name.endswith('-'+str(enemies))]
    assert len(set(selected))<=1,'Final comparison changed runtime'
(root/'final-matched-medians.json').write_text(json.dumps(final,indent=2)+'\n')
mass={}
for mode in ('none','objects','graphics','batch','both','both-batch'):
    rows=[json.loads(p.read_text()) for p in root.glob(f'mass-{mode}-r*/mass.json')]
    if rows:mass[mode]={'repetitions':len(rows),**{k:statistics.median(r[k] for r in rows) for k in rows[0]}}
(root/'mass-medians.json').write_text(json.dumps(mass,indent=2)+'\n')
stock={}
for mode in ('none','both','both-batch'):
    for stage in (1,2,3):
        for enemies in (16,32):
            rows=[json.loads(p.read_text()) for p in root.glob(f'stock-{mode}-l{stage}-{enemies}-r*/summary.json')]
            if rows:stock[f'{mode}-l{stage}-{enemies}']={'repetitions':len(rows),**{k:statistics.median(r[k] for r in rows) for k in rows[0]}}
(root/'stock-medians.json').write_text(json.dumps(stock,indent=2)+'\n')

# Publish only completed comparisons. Raw repetitions remain beside this table.
out=['# PERF6 measured results', '',
     'All FPS here are emulator measurements at 100% CPU and native resolution. '
     'Stock-loop values use guest time; diagnostic tables also record independent host time. '
     'Times are medians of completed repetitions, not confidence intervals.', '',
     '## Independent architecture experiments', '',
     'Three repetitions per variant; same rebuilt runtime within this series. '
     '`objects` owns particle lifetime/common clocks/tween state; `graphics` prepares native drawing; '
     '`batch` adds equivalent fan-to-triangle preparation to graphics.', '',
     '| Variant | Enemies | Repetitions | FPS guest / host | Update ms/step | Draw ms/present | Mean objects |',
     '|---|---:|---:|---:|---:|---:|---:|']
for name,d in medians.items():
    if name.startswith(('both-', 'both-batch-')):continue
    mode,enemies=name.rsplit('-',1)
    out.append(f"| {mode} | {enemies} | {d['repetitions']} | {d['guest_fps']:.2f} / {d['host_fps']:.2f} | {d['update_ms_per_step']:.3f} | {d['draw_ms']:.3f} | {d['objects_mean']:.2f} |")
out+=['', '## Final same-runtime control and combined candidate', '',
      'This separate table uses the final runtime including the RNG-state ownership repair. '
      'It must not be silently merged with the preceding runtime revision.', '',
      '| Variant | Enemies | Repetitions | FPS guest / host | Update ms/step | Draw ms/present | End debt ms |',
      '|---|---:|---:|---:|---:|---:|---:|']
for name,d in final.items():
    mode,enemies=name.rsplit('-',1)
    out.append(f"| {mode} | {enemies} | {d['repetitions']} | {d['guest_fps']:.2f} / {d['host_fps']:.2f} | {d['update_ms_per_step']:.3f} | {d['draw_ms']:.3f} | {d['debt_end_ms']:.2f} |")
out+=['', '## Equivalent 256-particle isolated fixture', '',
      'Exactly 240 one-step presentations / four simulated seconds, 256 live objects. '
      'First 60 steps are warmup. The one-step fixture FPS is diagnostic, not ordinary gameplay FPS. '
      'Native GPU counters are enabled equally in every variant.', '',
      '| Variant | Repetitions | Update ms/step | Draw ms/present | Diagnostic FPS | GPU calls | Vertices |',
      '|---|---:|---:|---:|---:|---:|---:|']
for name,d in mass.items():
    out.append(f"| {name} | {d['repetitions']} | {d['update_ms_per_step']:.3f} | {d['draw_ms_per_present']:.3f} | {d['guest_fps']:.2f} | {d['draw_calls_per_present']:.0f} | {d['vertices_per_present']:.0f} |")
out+=['', '## Ordinary New UI combat: frozen PERF5 against PERF6', '',
      'Two repetitions, reversed variant order on the second repetition; seed 327 reset '
      'before purchases and arena creation. Each run measures 600–605 fixed steps '
      '(10–10.083 simulated seconds), with the unchanged production loop. '
      'Presentation grouping and wall-clock effects can still change trajectories. '
      'FPS ranges show the actual two runs; medians are not proof of stable FPS.', '',
      '| Stage / roster | Enemies | PERF5 FPS median (range) | PERF6 FPS median (range) | FPS change | Update ms/step PF5 → PF6 | Draw ms PF5 → PF6 | End debt ms PF5 → PF6 |',
      '|---|---:|---:|---:|---:|---:|---:|---:|']
for stage,roster in ((1,'archer/scout/engineer/swordsman L1'),(2,'vagrant/swordsman/archer/scout L1'),(3,'wizard/archer/scout/cannoneer L3')):
    for enemies in (16,32):
        old=stock.get(f'none-l{stage}-{enemies}');new=stock.get(f'both-batch-l{stage}-{enemies}')
        if not old or not new:continue
        def fps_range(mode):
            values=[json.loads(p.read_text())['fps'] for p in root.glob(f'stock-{mode}-l{stage}-{enemies}-r*/summary.json')]
            return f'{min(values):.2f}–{max(values):.2f}'
        out.append(f"| {stage}: {roster} | {enemies} | {old['fps']:.2f} ({fps_range('none')}) | {new['fps']:.2f} ({fps_range('both-batch')}) | {(new['fps']/old['fps']-1)*100:+.1f}% | {old['update_ms_per_step']:.3f} → {new['update_ms_per_step']:.3f} | {old['draw_ms']:.3f} → {new['draw_ms']:.3f} | {old['debt_end_ms']:.1f} → {new['debt_end_ms']:.1f} |")
out+=['', '## Legacy UI stock-loop cross-check', '',
      'Stage 3, wizard/archer/scout/cannoneer L3, same 600–605-step protocol.', '',
      '| Variant | Enemies | Repetitions | FPS median (range) | Update ms/step | Draw ms/present | End debt ms |',
      '|---|---:|---:|---:|---:|---:|---:|']
legacy={}
for mode in ('none','both-batch'):
    for enemies in (16,32):
        rows=[json.loads(p.read_text()) for p in root.glob(f'legacy-{mode}-l3-{enemies}-r*/summary.json')]
        if not rows:continue
        d={k:statistics.median(r[k] for r in rows) for k in rows[0]}
        legacy[f'{mode}-{enemies}']={'repetitions':len(rows),**d}
        values=[r['fps'] for r in rows]
        out.append(f"| {mode} | {enemies} | {len(rows)} | {d['fps']:.2f} ({min(values):.2f}–{max(values):.2f}) | {d['update_ms_per_step']:.3f} | {d['draw_ms']:.3f} | {d['debt_end_ms']:.1f} |")
(root/'legacy-medians.json').write_text(json.dumps(legacy,indent=2)+'\n')
(root/'results.md').write_text('\n'.join(out)+'\n',encoding='utf8')
