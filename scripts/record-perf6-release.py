"""Record final source/runtime/artifact provenance after serial validation."""
from pathlib import Path
import csv, datetime, hashlib, json, os, shutil, subprocess
from zipfile import ZipFile

root = Path(__file__).resolve().parent.parent
dest = root / 'docs/performance/perf-06'
def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()
def write(name, data):
    (dest / name).write_text(json.dumps(data, indent=2) + '\n', encoding='utf8')

runtime = root / '.tools/perf6-candidate.3dsx'
assert digest(runtime) == digest(root / '.tools/lovepotion-luajit-build/lovepotion.3dsx')
metadata = json.loads((root / '.tools/native-LuaJIT-build.json').read_text(encoding='utf-8-sig'))
assert metadata['binary_sha256'].lower() == digest(runtime)
assert not metadata['prototypes']
lua = json.loads((root / '.tools/luajit-build.json').read_text(encoding='utf-8-sig'))
assert not lua['jit'] and not lua['ffi']
assert lua['library_sha256'].lower() == digest(root / '.tools/luajit-src/src/libluajit.a')
sources = {}
for pattern in ('native/*', 'port/*.lua', 'scripts/*.ps1', 'scripts/*.py', 'tests/azahar-*.lua', 'diagnostics/*.lua'):
    for path in root.glob(pattern):
        if path.is_file():sources[path.relative_to(root).as_posix()] = digest(path)
external = {}
for name in ('include/objects/randomgenerator/randomgenerator.hpp', 'source/objects/randomgenerator/randomgenerator.cpp',
             'include/utilities/driver/renderer/drawcommand.tcc', 'platform/ctr/include/utilities/driver/renderer_ext.hpp',
             'platform/ctr/source/utilities/driver/renderer/renderer_ext.cpp'):
    external[name] = digest(root / '.tools/lovepotion-src' / name)
write('source-provenance.json', {'recorded_at': datetime.datetime.now().astimezone().isoformat(),
    'base_commit': '47ac1cbdf2798bc3b1b63602a4ff974ec1d6000f',
    'upstream_commit': subprocess.check_output(['git', '-C', 'upstream/SNKRX', 'rev-parse', 'HEAD'], cwd=root, text=True).strip(),
    'native_build': metadata, 'luajit_build': lua, 'source_sha256': sources,
    'patched_runtime_sources_sha256': external})
environment = json.loads((dest / 'environment.json').read_text(encoding='utf-8-sig'))
environment.update(runtime_sha256=digest(runtime), emulator_version='2126.2', emulator_commit='219d743',
    settings_sha256=json.loads((dest / 'stock-both-batch-l1-16-r1/manifest.json').read_text())['settings_sha256'],
    date=datetime.datetime.now().astimezone().isoformat(), hash_seed='CTR PS random service; independent of gameplay RNG')
write('environment.json', environment)
artifacts = {}
artifact_dirs = {
    'snkrx3ds-game': root / 'dist/release',
    'snkrx3ds-game-legacy': root / 'dist/variants/snkrx3ds-game-legacy',
    'snkrx3ds-perf6-debug': root / 'dist/variants/snkrx3ds-perf6-debug',
}
for name, directory in artifact_dirs.items():
    for suffix in ('.3dsx', '-azahar.3dsx', '.love', '-sd.zip'):
        path = directory / (name + suffix)
        assert path.is_file(),path
        artifacts[path.relative_to(root).as_posix()] = {'bytes': path.stat().st_size, 'sha256': digest(path)}
write('release-artifacts.json', {'runtime_sha256': digest(runtime), 'artifacts': artifacts})
legacy_build = artifact_dirs['snkrx3ds-game-legacy'] / 'snkrx3ds-game-legacy.3dsx'
debug_build = artifact_dirs['snkrx3ds-perf6-debug'] / 'snkrx3ds-perf6-debug.3dsx'
with ZipFile(legacy_build) as legacy, ZipFile(debug_build) as debug:
    assert legacy.namelist() == debug.namelist()
    assert all(legacy.read(name) == debug.read(name) for name in legacy.namelist())
for name in ('port-test-result.txt', 'render-test-result.txt'):
    path = root / 'build' / name
    assert path.read_text().startswith('PASS:')
    shutil.copy2(path, dest / ('desktop-' + name))

# Explicit proof that all planned matrices completed; partial files do not pass.
for mode in ('none', 'objects', 'graphics', 'batch'):
    for enemies in (16, 32):
        for repeat in (1, 2, 3):assert (dest / f'ind-{mode}-{enemies}-r{repeat}/manifest.json').exists()
for mode in ('none', 'objects', 'graphics', 'batch', 'both-batch'):
    for repeat in (1, 2, 3):assert (dest / f'mass-{mode}-r{repeat}/manifest.json').exists()
for enemies in (16, 32):
    for repeat in (1, 2, 3):
        assert (dest / f'final-none-{enemies}-r{repeat}/manifest.json').exists()
        assert (dest / f'combined-both-batch-{enemies}-r{repeat}/manifest.json').exists()
    for mode in ('none', 'objects', 'graphics', 'both-batch'):
        assert (dest / f'equivalence-{mode}-{enemies}/manifest.json').exists()
    for repeat in (1, 2):
        for mode in ('none', 'both-batch'):
            assert (dest / f'legacy-{mode}-l3-{enemies}-r{repeat}/manifest.json').exists()
            for stage in (1, 2, 3):assert (dest / f'stock-{mode}-l{stage}-{enemies}-r{repeat}/manifest.json').exists()
for scenario,ui in (('native','new'),('render','new'),('integration','new'),('integration','legacy')):
    assert (dest / f'release-{scenario}-{ui}/benchmark.txt').read_text().startswith('complete')
for ui in ('new','legacy'):assert (dest / f'release-production-{ui}.txt').read_text().startswith('PASS:')
assert json.loads((dest / 'release-long-projectiles-l3-16/summary.json').read_text())['steps'] >= 6000
assert len(json.loads((dest / 'equivalence.json').read_text())) == 8

rows = list(csv.DictReader((dest / 'profile-both-batch-32/scopes.csv').open()))
profile = json.loads((dest / 'summary.json').read_text())['profile-both-batch-32']
long = json.loads((dest / 'release-long-projectiles-l3-16/summary.json').read_text())
lines = ['# Final release checks and remaining costs', '',
    'All native/render/New/Legacy integration tests and both ordinary 30-second startup tests completed. '
    'Both render framebuffers match the preserved PERF5 reference byte for byte. '
    'The eight canonical-order equivalence traces each contain 600 equal one-step object/enemy/time samples.', '',
    '## Instrumented 32-enemy diagnosis', '',
    'These scopes add overhead. Values below are instrumented, not production FPS, and native '
    'owned particle work does not enter the original common/timer scopes. Exclusive values '
    'exclude nested instrumented methods; they are still not disjoint from all native probe categories.', '',
    '| Scope | Calls | Inclusive ms/step | Exclusive ms/step |', '|---|---:|---:|---:|']
for r in sorted(rows,key=lambda r:float(r['exclusive_ms']),reverse=True):
    lines.append(f"| {r['scope']} | {r['calls']} | {float(r['inclusive_ms'])/profile['steps']:.3f} | {float(r['exclusive_ms'])/profile['steps']:.3f} |")
lines += ['', f"Whole instrumented update: {profile['update_ms_per_step']:.3f} ms/step; "
    f"native physics {profile['native_physics_ms_per_step']:.3f} ms/step, binding collision callbacks "
    f"{profile['callback_ms_per_step']:.3f} ms/step (nested, do not add them twice).", '',
    '## 100-second stock-loop projectile fight', '',
    'New UI, arena level 3, wizard/archer/scout/cannoneer L3, 16 replenished enemies. '
    'The unchanged production loop executes every owed simulation step.', '',
    f"Completed {long['steps']:.0f} steps / {long['simulation_seconds']:.3f} simulated seconds in "
    f"{long['elapsed_seconds']:.3f} guest wall seconds; average {long['fps']:.2f} FPS, "
    f"{long['update_ms_per_step']:.3f} ms/step, {long['draw_ms']:.3f} ms draw/present. "
    f"End/max debt: {long['debt_end_ms']:.2f}/{long['debt_max_ms']:.2f} ms. "
    f"Lua heap start/end/maximum: {long['heap_start_mb']:.2f}/{long['heap_end_mb']:.2f}/{long['heap_max_mb']:.2f} MiB. "
    f"Maximum objects/effects/projectiles: {long['objects_max']:.0f}/{long['effects_max']:.0f}/{long['projectiles_max']:.0f}. "
    f"Actual enemy range: {long['enemies_min']:.0f}–{long['enemies_max']:.0f}; the target is a minimum, and original spawning continues.", '',
    'This finite-duration result does not prove a permanent memory plateau or stable per-frame FPS. '
    'Native pool/vertex memory is outside the reported Lua heap. Raw frame timing and all object counts '
    'are retained in release-long-projectiles-l3-16/frame-metrics.csv.']
(dest / 'release-validation.md').write_text('\n'.join(lines) + '\n',encoding='utf8')
print('PASS: all PERF6 matrices, release checks, runtime/source and artifact provenance recorded')
