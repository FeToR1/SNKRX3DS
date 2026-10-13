"""Check production payloads, expected upstream patches and both UI variants."""
from pathlib import Path
from zipfile import ZipFile
import hashlib
import argparse
import json
root = Path(__file__).resolve().parent.parent
p=argparse.ArgumentParser()
p.add_argument('--runtime',type=Path,default=root/'.tools/lovepotion-luajit-build/lovepotion.3dsx')
p.add_argument('--new',default='snkrx3ds-game')
p.add_argument('--legacy',default='snkrx3ds-game-legacy')
p.add_argument('--native-math',choices=('lua','native'),default='lua')
p.add_argument('--perf6',choices=('off','objects','graphics','batch','both','both-batch'),default='both-batch')
p.add_argument('--optimizations',choices=('on','off'),default='on')
a=p.parse_args()
runtime = a.runtime.read_bytes()
def artifact_dir(name):
    if name == 'snkrx3ds-game':
        return root / 'dist/release'
    return root / 'dist/variants' / name

def check(name, ui):
    directory = artifact_dir(name)
    binary = directory / f'{name}.3dsx'
    assert binary.read_bytes().startswith(runtime), 'Unexpected hardware runtime prefix'
    with ZipFile(binary) as game, ZipFile(directory / f'{name}-azahar.3dsx') as emulator, ZipFile(directory / f'{name}.love') as archive:
        assert game.namelist() == emulator.namelist() == archive.namelist()
        for entry in game.namelist():
            assert game.read(entry) == emulator.read(entry) == archive.read(entry), entry
        assert game.read('snkrx.lua') == (root / 'upstream/SNKRX/main.lua').read_bytes()
        math_value='true' if a.native_math=='native' else 'false'
        opt_value=str(a.optimizations=='on').lower()
        assert game.read('port_config.lua').decode().strip() == f"return {{ui = '{ui}', native = true, native_math = {math_value}, optimizations = {opt_value}}}"
        options={'objects':a.perf6 in ('objects','both','both-batch'),'graphics':a.perf6 in ('graphics','batch','both','both-batch'),'batch':a.perf6 in ('batch','both-batch')}
        expected='return {'+','.join(k+'='+str(v).lower() for k,v in options.items())+'}'
        assert game.read('perf6_config.lua').decode().strip()==expected
        assert game.read('perf6.lua')==(root/'port/perf6.lua').read_bytes()
        assert game.read('design.lua')==(root/'port/design.lua').read_bytes()
        assert not {'benchmark.lua','diagnostic.lua','particle_prototype.lua','separation_prototype.lua'}.intersection(game.namelist())
        assert b'particle_step' not in runtime and b'cloud_create' not in runtime, 'Diagnostic prototypes leaked into production'
        if a.optimizations == 'off':
            assert b'p6_pool' not in runtime, 'Native acceleration was compiled into the disabled build'
        manifest=json.loads(game.read('build_manifest.json'))
        assert manifest['runtime_sha256']==hashlib.sha256(runtime).hexdigest()
        for entry,digest in manifest['payload_sha256'].items():
            assert hashlib.sha256(game.read(entry)).hexdigest()==digest, entry
        assert all(entry.date_time==(2000,1,1,0,0,0) for entry in archive.infolist())
        assert all(game.read('assets/sounds/'+path.name)==path.read_bytes()
                   for path in (root/'upstream/SNKRX/assets/sounds').glob('*.ogg'))
        assert all('assets/fonts/'+path.stem+'.bcfnt' in game.namelist()
                   for path in (root/'upstream/SNKRX/assets/fonts').glob('*.ttf'))
        assert game.read('LuaJIT-COPYRIGHT') == (root/'.tools/luajit-src/COPYRIGHT').read_bytes()
        assert b'Random(327)' not in game.read('main.lua') and b'SNKRX_BENCHMARK = true' not in game.read('main.lua')
        changes, untouched = [], 0
        for path in (root / 'upstream/SNKRX').rglob('*.lua'):
            entry = path.relative_to(root / 'upstream/SNKRX').as_posix()
            if entry in ('conf.lua', 'main.lua'): continue
            if game.read(entry) != path.read_bytes(): changes.append(entry)
            else: untouched += 1
        expected_changes = {'engine/game/gameobject.lua', 'engine/game/group.lua', 'objects.lua', 'player.lua'} if a.optimizations == 'on' else {'engine/game/group.lua'}
        assert set(changes) == expected_changes, changes
    with ZipFile(directory / f'{name}-sd.zip') as sd:
        assert sd.namelist() == [f'3ds/{name}/{name}.3dsx']
        assert sd.read(sd.namelist()[0]) == binary.read_bytes()
    print(f'PASS: {name}: {untouched} unchanged upstream Lua modules, {len(changes)} expected patches; assets, provenance, production archive parity and SD ZIP')
    print(f'{binary.stat().st_size} bytes; SHA256 {hashlib.sha256(binary.read_bytes()).hexdigest()}')
check(a.new, 'New')
check(a.legacy, 'Legacy')
with ZipFile(artifact_dir(a.new) / f'{a.new}.love') as new, ZipFile(artifact_dir(a.legacy) / f'{a.legacy}.love') as legacy:
    assert new.namelist() == legacy.namelist()
    for entry in new.namelist():
        if entry not in ('port_config.lua','build_manifest.json'): assert new.read(entry) == legacy.read(entry), entry
print('PASS: Legacy/New use identical gameplay and optimization code; only UI config differs')
