"""Check production payloads, expected upstream patches and both UI variants."""
from pathlib import Path
from zipfile import ZipFile
import hashlib
root = Path(__file__).resolve().parent.parent
runtime = (root / '.tools/lovepotion-build/lovepotion.3dsx').read_bytes()
def check(name, ui):
    binary = root / f'dist/{name}.3dsx'
    assert binary.read_bytes().startswith(runtime), 'Unexpected hardware runtime prefix'
    with ZipFile(binary) as game, ZipFile(root / f'dist/{name}-azahar.3dsx') as emulator, ZipFile(root / f'dist/{name}.love') as archive:
        assert game.namelist() == emulator.namelist() == archive.namelist()
        for entry in game.namelist():
            assert game.read(entry) == emulator.read(entry) == archive.read(entry), entry
        assert game.read('snkrx.lua') == (root / 'upstream/SNKRX/main.lua').read_bytes()
        assert game.read('port_config.lua').decode().strip() == f"return {{ui = '{ui}', native = true}}"
        assert 'benchmark.lua' not in game.namelist()
        assert b'Random(327)' not in game.read('main.lua') and b'SNKRX_BENCHMARK = true' not in game.read('main.lua')
        changes, untouched = [], 0
        for path in (root / 'upstream/SNKRX').rglob('*.lua'):
            entry = path.relative_to(root / 'upstream/SNKRX').as_posix()
            if entry in ('conf.lua', 'main.lua'): continue
            if game.read(entry) != path.read_bytes(): changes.append(entry)
            else: untouched += 1
        assert set(changes) == {'engine/game/gameobject.lua', 'engine/game/group.lua', 'objects.lua', 'player.lua'}, changes
    with ZipFile(root / f'dist/{name}-sd.zip') as sd:
        assert sd.namelist() == [f'3ds/{name}/{name}.3dsx']
        assert sd.read(sd.namelist()[0]) == binary.read_bytes()
    print(f'PASS: {name}: {untouched} unchanged upstream Lua modules, four expected patches; production archive parity and SD ZIP')
    print(f'{binary.stat().st_size} bytes; SHA256 {hashlib.sha256(binary.read_bytes()).hexdigest()}')
check('snkrx3ds-game', 'New')
check('snkrx3ds-game-legacy', 'Legacy')
with ZipFile(root / 'dist/snkrx3ds-game.love') as new, ZipFile(root / 'dist/snkrx3ds-game-legacy.love') as legacy:
    assert new.namelist() == legacy.namelist()
    for entry in new.namelist():
        if entry != 'port_config.lua': assert new.read(entry) == legacy.read(entry), entry
print('PASS: Legacy/New use identical gameplay and optimization code; only UI config differs')
