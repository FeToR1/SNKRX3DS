"""Serial PERF6 comparisons. Never run multiple emulator jobs simultaneously."""
from pathlib import Path
import argparse,subprocess
root=Path(__file__).resolve().parent.parent
p=argparse.ArgumentParser()
p.add_argument('phase',choices=('independent','combined','stock','deterministic','equivalence','profile','final-control'))
p.add_argument('--candidate',choices=('both','batch','both-batch','graphics','objects'),default='both-batch')
a=p.parse_args()
runtime=root/'.tools/perf6-candidate.3dsx'
def run(*cmd):
    subprocess.run(list(map(str,cmd)),cwd=root,check=True)
def game(mode,ui='New'):
    return root/'.tools'/f'perf6-{mode}-{ui.lower()}.love'
def diagnostic(case,mode,enemies,*extra):
    run('python','scripts/run-perf5.py',case,'--runtime-path',runtime,'--game',game(mode),
        '--native','--early-frame','--policy','real','--enemies',enemies,
        '--steps',600,'--frames',1200,'--output-root','docs/performance/perf-06',*extra)
if a.phase=='final-control':
    for repeat in range(1,4):
        for enemies in (16,32):diagnostic(f'final-none-{enemies}-r{repeat}','none',enemies)
elif a.phase=='independent':
    for repeat in range(1,4):
        modes=['none','objects','graphics','batch']
        modes=modes[repeat-1:]+modes[:repeat-1]
        for enemies in (16,32):
            for mode in modes:
                print(f'RUN independent {repeat} {enemies} {mode}',flush=True)
                diagnostic(f'ind-{mode}-{enemies}-r{repeat}',mode,enemies)
elif a.phase=='combined':
    # Independent measurements must exist before combining architectures.
    for mode in ('none','objects','graphics','batch'):
        for enemies in (16,32):
            for repeat in range(1,4):
                assert (root/'docs/performance/perf-06'/f'ind-{mode}-{enemies}-r{repeat}'/'manifest.json').exists()
    for repeat in range(1,4):
        for enemies in (16,32):
            diagnostic(f'combined-{a.candidate}-{enemies}-r{repeat}',a.candidate,enemies)
elif a.phase=='stock':
    for repeat in (1,2):
        for stage,roster,hero_level in ((1,'colors',1),(2,'classic',1),(3,'projectiles',3)):
            for enemies in (16,32):
                for mode in (['none',a.candidate] if repeat==1 else [a.candidate,'none']):
                    case=f'stock-{mode}-l{stage}-{enemies}-r{repeat}'
                    print('RUN',case,flush=True)
                    control=root/'.tools/perf6-control'
                    run('python','scripts/run-release-stress.py',case,'--game',control/'new.love' if mode=='none' else game(mode),
                        '--runtime',control/'runtime.3dsx' if mode=='none' else runtime,'--enemies',enemies,'--frames',600,'--steps',600,
                        '--roster',roster,'--level',hero_level,'--arena-level',stage,
                        '--output-root','docs/performance/perf-06')
elif a.phase in ('deterministic','equivalence'):
    for enemies in (16,32):
        for mode in ('none','objects','graphics',a.candidate):
            run('python','scripts/run-perf5.py',f'{a.phase}-{mode}-{enemies}',
                '--runtime-path',runtime,'--game',game(mode),'--native','--early-frame',
                '--policy','one','--virtual-clock','--enemies',enemies,'--steps',600,
                '--frames',600,'--output-root','docs/performance/perf-06',*(['--ordered-triggers'] if a.phase=='equivalence' else []))
elif a.phase=='profile':
    diagnostic(f'profile-{a.candidate}-32',a.candidate,32,'--scopes','--probe')
