"""Build a test-only game archive without modifying the distributable game."""
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
import argparse

parser = argparse.ArgumentParser()
parser.add_argument('--baseline', action='store_true')
parser.add_argument('--game', type=Path)
parser.add_argument('--enemies', type=int, default=8)
parser.add_argument('--frames', type=int, default=120)
parser.add_argument('--heroes', type=int, choices=(1, 2, 3, 4), default=1)
parser.add_argument('--scenario', choices=('stress', 'integration', 'native', 'render', 'perf6','perf6-mass','audio'), default='stress')
parser.add_argument('--native', action='store_true')
parser.add_argument('--roster', choices=('classic', 'colors', 'projectiles'), default='classic')
parser.add_argument('--unit-level', type=int, choices=(1, 3), default=1)
parser.add_argument('--arena-level',type=int,choices=(1,2,3),default=1)
parser.add_argument('--steps',type=int,default=0)
args = parser.parse_args()

root = Path(__file__).resolve().parent.parent
output = root / '.tools/snkrx3ds-benchmark.love'
baseline = args.baseline
with ZipFile(args.game or root / 'dist/release/snkrx3ds-game.love') as source, ZipFile(output, 'w', ZIP_DEFLATED) as target:
    for item in source.infolist():
        data = source.read(item.filename)
        if item.filename == 'conf.lua':
            data = data.replace(b'snkrx3ds-original', b'snkrx3ds-benchmark')
        elif item.filename == 'port_config.lua':
            data = data.replace(b'return ', b'local c = ', 1)
            data += f'\nc.native = {str(args.native).lower()}\nreturn c\n'.encode()
        elif item.filename in ('profile.lua', 'metrics.lua'):
            # Identical profiling hooks in both archives; disabled in FPS tests.
            data = (root / 'port' / item.filename).read_bytes()
        elif item.filename == 'main.lua':
            data = b'SNKRX_BENCHMARK = true\n' + data
            data = data.replace(b'Random()', b'Random(327)')
            data += b"\nrequire('metrics').install()\nrequire('benchmark').install()\n"
        elif baseline and item.filename in ('objects.lua', 'player.lua', 'engine/game/gameobject.lua'):
            data = (root / 'upstream/SNKRX' / item.filename).read_bytes()
        elif baseline and item.filename == 'optimizations.lua':
            data = b'return {install = function() end}\n'
        target.writestr(item.filename, data)
    if 'metrics.lua' not in source.namelist():
        target.writestr('metrics.lua', (root / 'port/metrics.lua').read_bytes())
    scenario_file = {'stress': 'azahar-benchmark.lua', 'integration': 'azahar-integration.lua', 'native': 'azahar-native.lua', 'render': 'azahar-render.lua','perf6':'azahar-perf6.lua','perf6-mass':'azahar-perf6-mass.lua','audio':'azahar-audio.lua'}[args.scenario]
    if args.scenario=='integration' and b"ui = 'Legacy'" in source.read('port_config.lua'):
        scenario_file='azahar-integration-legacy.lua'
    benchmark = (root / 'tests' / scenario_file).read_bytes()
    benchmark = benchmark.replace(b'enemyTarget = 8, sampleFrames = 120',
                                  f'enemyTarget = {args.enemies}, sampleFrames = {args.frames}'.encode())
    benchmark = benchmark.replace(b'heroTarget = 1}', f'heroTarget = {args.heroes}}}'.encode())
    benchmark = benchmark.replace(b'function B.install()', f"B.rosterType = '{args.roster}'\nB.unitLevel = {args.unit_level}\nB.arenaLevel = {args.arena_level}\nB.sampleSteps = {args.steps}\nfunction B.install()".encode())
    benchmark = benchmark.replace(b"input.keyboard_state['return'] = true",f"current.level = {args.arena_level}\n        input.keyboard_state['return'] = true".encode())
    target.writestr('benchmark.lua', benchmark)
    if args.scenario == 'native':
        target.writestr('particle_prototype.lua', (root/'diagnostics/particles.lua').read_bytes())
        target.writestr('reference-gameobject.lua', (root/'upstream/SNKRX/engine/game/gameobject.lua').read_bytes())
        target.writestr('reference-shared.lua', (root/'upstream/SNKRX/shared.lua').read_bytes())
runtime = root / '.tools/lovepotion-3.0.2/benchmark-runtime.3dsx'
(root / '.tools/snkrx3ds-benchmark.3dsx').write_bytes(runtime.read_bytes() + output.read_bytes())
print('Built isolated Azahar benchmark' + (' (baseline)' if baseline else ''))
