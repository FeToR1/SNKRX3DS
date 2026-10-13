"""Serial release checks and representative Legacy/long stock-loop combat.

Run after the architecture timing series, never beside another emulator job.
The native runtime and production game archives must already be built.
"""
from pathlib import Path
import argparse, hashlib, json, os, shutil, subprocess

root = Path(__file__).resolve().parent.parent
p = argparse.ArgumentParser()
p.add_argument('phase', choices=('regressions', 'legacy', 'long', 'startup'))
a = p.parse_args()
runtime = root / '.tools/perf6-candidate.3dsx'
dest = root / 'docs/performance/perf-06'
save = Path(os.environ['APPDATA']) / 'Azahar/sdmc/save/snkrx3ds-benchmark'

def run(*args):
    subprocess.run(list(map(str, args)), cwd=root, check=True)

artifacts = {
    'New': root / 'dist/release/snkrx3ds-game',
    'Legacy': root / 'dist/variants/snkrx3ds-game-legacy/snkrx3ds-game-legacy',
}

def game(ui):
    return artifacts[ui].with_suffix('.love')

if a.phase == 'regressions':
    for scenario, ui in (('native', 'New'), ('render', 'New'), ('integration', 'New'), ('integration', 'Legacy')):
        run('powershell', '-NoProfile', '-File', 'scripts/benchmark-game.ps1',
            '-Native', '-RuntimePath', runtime, '-GameArchive', game(ui),
            '-Scenario', scenario, '-Wait', '-TimeoutMinutes', 5)
        folder = dest / f'release-{scenario}-{ui.lower()}'
        folder.mkdir(exist_ok=True)
        for name in ('benchmark.txt', 'boot-status.txt'):
            shutil.copy2(save / name, folder / name)
        if scenario == 'render':
            hashes = {}
            for screen in ('top', 'bottom'):
                name = f'render-{screen}.bgr'
                shutil.copy2(save / name, folder / name)
                shutil.copy2(save / f'render-{screen}.size', folder / f'render-{screen}.size')
                hashes[screen] = hashlib.sha256((folder / name).read_bytes()).hexdigest()
            expected = json.loads((dest.parent / 'perf-05/release-render-pixels.json').read_text())
            assert all(hashes[k] == expected[k]['sha256'] for k in hashes), hashes
            (folder / 'pixel-equivalence.json').write_text(json.dumps(hashes, indent=2) + '\n')
        source = root / 'tests' / ('azahar-integration-legacy.lua' if scenario == 'integration' and ui == 'Legacy' else f'azahar-{scenario}.lua')
        shutil.copy2(source, folder / 'fixture.lua')
        manifest = {'ui': ui, 'scenario': scenario, 'runtime_sha256': hashlib.sha256(runtime.read_bytes()).hexdigest(),
                    'game_sha256': hashlib.sha256(game(ui).read_bytes()).hexdigest()}
        (folder / 'manifest.json').write_text(json.dumps(manifest, indent=2) + '\n')
elif a.phase == 'legacy':
    for repeat in (1, 2):
        for enemies in (16, 32):
            for mode in (('none', 'both-batch') if repeat == 1 else ('both-batch', 'none')):
                control = root / '.tools/perf6-control'
                run('python', 'scripts/run-release-stress.py', f'legacy-{mode}-l3-{enemies}-r{repeat}',
                    '--game', control / 'legacy.love' if mode == 'none' else game('Legacy'),
                    '--runtime', control / 'runtime.3dsx' if mode == 'none' else runtime,
                    '--enemies', enemies, '--frames', 600, '--steps', 600,
                    '--roster', 'projectiles', '--level', 3, '--arena-level', 3, '--output-root', dest)
elif a.phase == 'long':
    run('python', 'scripts/run-release-stress.py', 'release-long-projectiles-l3-16',
        '--game', game('New'), '--runtime', runtime, '--enemies', 16, '--frames', 6000,
        '--steps', 6000, '--roster', 'projectiles', '--level', 3, '--arena-level', 3, '--output-root', dest)
elif a.phase == 'startup':
    for ui in ('New', 'Legacy'):
        artifact = artifacts[ui]
        run('python', 'scripts/test-production.py', '--artifact', artifact.with_name(f'{artifact.name}-azahar.3dsx'),
            '--output', dest / f'release-production-{ui.lower()}.txt')
