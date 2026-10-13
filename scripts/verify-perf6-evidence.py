"""Assert visual equivalence and equal-work fixtures from saved raw artifacts."""
from pathlib import Path
import hashlib,json,csv
root=Path(__file__).resolve().parent.parent/'docs/performance/perf-06'
modes={}
for p in sorted(root.glob('check-*/manifest.json')):
    d=json.loads(p.read_text());modes[d['mode']]=d
    for name,expected in d['images'].items():assert hashlib.sha256((p.parent/name).read_bytes()).hexdigest()==expected
reference=modes['none']
assert set(modes)=={'none','objects','graphics','batch','both','both-batch'}
for mode,d in modes.items():
    assert d['runtime_sha256']==reference['runtime_sha256'],mode
    assert d['images']==reference['images'],mode
(root/'pixel-equivalence.json').write_text(json.dumps({'passed':True,'modes':modes},indent=2)+'\n')
mass={}
for p in root.glob('mass-*/manifest.json'):
    d=json.loads(p.read_text());state=json.loads((p.parent/'mass.json').read_text())
    mass[p.parent.name]={'images':d['images'],'checksum':state['checksum'],'steps':state['steps'],'count':state['count']}
if mass:
    reference=mass['mass-none-r1']
    for name,d in mass.items():assert d==reference,name
    (root/'mass-equivalence.json').write_text(json.dumps({'passed':True,'fixtures':mass},indent=2)+'\n')
def counts(p):
    return [{k:r[k] for k in ('steps','total_steps','simulation_ms','enemies','objects')} for r in csv.DictReader(p.open())]

# An identical gameplay seed does not fix LuaJIT's separate hash seed. Preserve
# the observed baseline-vs-baseline difference rather than blaming an adapter
# or asserting that ordinary combat is cross-process deterministic.
baseline=root/'deterministic-none-16/diagnostic.csv'
repeat=root/'deterministic-repeat-none-16/diagnostic.csv'
if baseline.exists() and repeat.exists():
    left,right=counts(baseline),counts(repeat)
    differences=[i+1 for i,(a,b) in enumerate(zip(left,right)) if a!=b]
    assert differences,'Update the hash-order audit: baseline now matched'
    (root/'cross-process-randomness.json').write_text(json.dumps({
        'gameplay_seed':327,'virtual_clock':True,'perf6_disabled_in_both':True,
        'equal_trace':False,'first_different_frame':differences[0],
        'different_frames':len(differences),'reference':str(baseline.relative_to(root)),
        'repeat':str(repeat.relative_to(root)),
        'reason':'Independent VM string hashing changes unordered callback traversal; gameplay seed alone is insufficient.'
    },indent=2)+'\n')

deterministic={}
for enemies in (16,32):
    prefix=f'equivalence-none-{enemies}'
    if not (root/prefix/'diagnostic.csv').exists():continue
    reference=counts(root/prefix/'diagnostic.csv')
    for p in root.glob(f'equivalence-*-{enemies}/diagnostic.csv'):
        manifest=json.loads((p.parent/'manifest.json').read_text())
        assert manifest['ordered_triggers'] and manifest['virtual_clock'] and manifest['policy']=='one'
        assert counts(p)==reference,p
        deterministic[p.parent.name]={'frames':len(reference),'equal_object_count_trace':True,
            'canonical_trigger_order':True,'production_fps_claim':False}
if deterministic:(root/'equivalence.json').write_text(json.dumps(deterministic,indent=2)+'\n')
print('PASS: PERF6 saved image/state/equal-work evidence')
