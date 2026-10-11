"""Optional Lua library selection for a complete build with matching headers."""
from pathlib import Path
root=Path(__file__).resolve().parent.parent
path=root/'.tools/lovepotion-src/CMakeLists.txt'
data=path.read_text()
marker='# SNKRX3DS: optional interpreter-only LuaJIT'
if marker not in data:
    data=data.replace('PkgConfig::lua51','snkrx_lua')
    anchor='pkg_check_modules(lua51 REQUIRED IMPORTED_TARGET lua51)'
    assert data.count(anchor)==1
    data=data.replace(anchor,anchor+'''
# SNKRX3DS: optional interpreter-only LuaJIT
add_library(snkrx_lua INTERFACE)
set(SNKRX_BIT_MODULE luabit)
if(SNKRX_LUAJIT_LIBRARY)
    target_include_directories(snkrx_lua INTERFACE "${SNKRX_LUAJIT_INCLUDE}")
    target_link_libraries(snkrx_lua INTERFACE "${SNKRX_LUAJIT_LIBRARY}")
    set(SNKRX_BIT_MODULE "")
else()
    target_link_libraries(snkrx_lua INTERFACE PkgConfig::lua51)
endif()
''')
    anchor='modplug luabit lua53'
    assert data.count(anchor)==1
    data=data.replace(anchor,'modplug ${SNKRX_BIT_MODULE} lua53')
    path.write_text(data)
print('Applied optional LuaJIT library and header selection.')
