"""Relink the same compiled backend against an interpreter-only LuaJIT.

Experimental only: it must pass semantic tests before being a release runtime.
No toolchain libraries are replaced. Run after building the native backend.
"""
from pathlib import Path
import hashlib
import json
import subprocess
import argparse
import shlex
p=argparse.ArgumentParser()
p.add_argument('--lua', choices=('stock', 'luajit'), default='luajit')
p.add_argument('--box2d', type=Path)
p.add_argument('--output', default='perf5-luajit')
p.add_argument('--build', type=Path, default=Path('.tools/lovepotion-build'))
p.add_argument('--keep-lua', action='store_true')
p.add_argument('--timer-object', type=Path)
p.add_argument('--lua-library',type=Path)
a=p.parse_args()
root=Path(__file__).resolve().parent.parent
unix='/' + root.drive[0].lower() + root.as_posix()[2:]
assert Path(a.output).name==a.output
build=a.build.resolve()
buildunix='/' + build.drive[0].lower() + build.as_posix()[2:]
library=root/'.tools/luajit-src/src/libluajit.a'
if a.lua=='luajit': assert library.exists()
command=(build/'CMakeFiles/lovepotion.dir/link.txt').read_text()
if a.lua_library:
    assert a.keep_lua and a.lua=='luajit'
    old=unix+'/.tools/luajit-src/src/libluajit.a'
    assert command.count(old)==1
    library=a.lua_library.resolve(); libunix='/' + library.drive[0].lower() + library.as_posix()[2:]
    command=command.replace(old,libunix)
if not a.keep_lua: assert command.count('/opt/devkitpro/portlibs/3ds/lib/liblua5.1.a')==1
if a.lua=='luajit' and not a.keep_lua:
    command=command.replace('/opt/devkitpro/portlibs/3ds/lib/liblua5.1.a',shlex.quote(unix+'/.tools/luajit-src/src/libluajit.a'))
    # LuaJIT provides its own API-compatible bit module.
    command=command.replace('libluabit.a ','')
if a.box2d:
    assert command.count('-lbox2d ')==1
    box=a.box2d.resolve(); boxunix='/' + box.drive[0].lower() + box.as_posix()[2:]
    command=command.replace('-lbox2d ',shlex.quote(boxunix)+' ')
if a.timer_object:
    assert not a.box2d
    obj=a.timer_object.resolve(); objunix='/' + obj.drive[0].lower() + obj.as_posix()[2:]
    command=command.replace('-lbox2d ',shlex.quote(objunix)+' -lbox2d ')
command=command.replace('-o lovepotion.elf','-o '+shlex.quote(unix+'/.tools/'+a.output+'.elf'))
script=root/'.tools/link-luajit.sh'
script.write_text('set -e\ncd '+shlex.quote(buildunix)+'\n'+command+'\n'+
    '/opt/devkitpro/tools/bin/3dsxtool '+shlex.quote(unix+'/.tools/'+a.output+'.elf')+' '+
    shlex.quote(unix+'/.tools/'+a.output+'.3dsx')+' '+
    shlex.quote('--smdh='+buildunix+'/lovepotion.smdh')+' '+
    shlex.quote('--romfs='+unix+'/.tools/lovepotion-src/platform/ctr/romfs')+'\n',encoding='utf8')
subprocess.run([r'C:\devkitPro\msys2\usr\bin\bash.exe','-lc','bash '+shlex.quote(unix+'/.tools/link-luajit.sh')],check=True)
commit=subprocess.check_output(['git','-C',str(root/'.tools/luajit-src'),'rev-parse','HEAD'],text=True).strip()
metadata={'lua':a.lua, 'source_commit':commit if a.lua=='luajit' else None,'jit':False,'ffi':False,'system_allocator':True,
          'library_sha256':hashlib.sha256(library.read_bytes()).hexdigest(),
          'runtime_sha256':hashlib.sha256((root/'.tools'/ (a.output+'.3dsx')).read_bytes()).hexdigest(),
          'box2d':str(a.box2d) if a.box2d else '3ds portlibs 2.4.1',
          'timer_object':str(a.timer_object) if a.timer_object else None,
          'hash_seed':'CTR PS_GenerateRandomBytes' if a.keep_lua else 'exploratory; see initial prototype build',
          'note':'Same compiled backend objects; matched public headers when --keep-lua uses the full LuaJIT build. Diagnostic library overrides require their own tests.'}
(root/'docs/performance/perf-05'/ (a.output+'-build.json')).write_text(json.dumps(metadata,indent=2)+'\n')
print('Linked experimental runtime '+a.output)
