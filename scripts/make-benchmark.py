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
args = parser.parse_args()

root = Path(__file__).resolve().parent.parent
output = root / '.tools/snkrx3ds-benchmark.love'
baseline = args.baseline
with ZipFile(args.game or root / 'dist/snkrx3ds-game.love') as source, ZipFile(output, 'w', ZIP_DEFLATED) as target:
    for item in source.infolist():
        data = source.read(item.filename)
        if item.filename == 'conf.lua':
            data = data.replace(b'snkrx3ds-original', b'snkrx3ds-benchmark')
        elif item.filename == 'profile.lua':
            # Identical profiling hooks in both archives; disabled in FPS tests.
            data = (root / 'port/profile.lua').read_bytes()
        elif item.filename == 'main.lua':
            data = data.replace(b'Random()', b'Random(327)')
            data += b"\nrequire('benchmark').install()\n"
        elif baseline and item.filename in ('objects.lua', 'player.lua', 'engine/game/gameobject.lua'):
            data = (root / 'upstream/SNKRX' / item.filename).read_bytes()
        elif baseline and item.filename == 'optimizations.lua':
            data = b'return {install = function() end}\n'
        target.writestr(item.filename, data)
    benchmark = (root / 'tests/azahar-benchmark.lua').read_bytes()
    benchmark = benchmark.replace(b'enemyTarget = 8, sampleFrames = 120',
                                  f'enemyTarget = {args.enemies}, sampleFrames = {args.frames}'.encode())
    benchmark = benchmark.replace(b'heroTarget = 1}', f'heroTarget = {args.heroes}}}'.encode())
    target.writestr('benchmark.lua', benchmark)
runtime = root / '.tools/lovepotion-3.0.2/benchmark-runtime.3dsx'
(root / '.tools/snkrx3ds-benchmark.3dsx').write_bytes(runtime.read_bytes() + output.read_bytes())
print('Built isolated Azahar benchmark' + (' (baseline)' if baseline else ''))
