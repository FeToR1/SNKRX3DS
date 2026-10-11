"""Apply the small, reviewable extension to the cached LÖVEPotion source."""
from pathlib import Path
root = Path(__file__).resolve().parent.parent
runtime = root / '.tools/lovepotion-src'
main = runtime / 'source/main.cpp'
text = main.read_text(encoding='utf8')
declaration = 'extern "C" int luaopen_snkrx_native(lua_State* L);\n'
if declaration not in text:
    text = text.replace('using namespace love;', 'using namespace love;\n' + declaration, 1)
    anchor = '    luaopen_bit(L);'
    assert text.count(anchor) == 1
    text = text.replace(anchor, anchor + '\n    luax::Preload(L, luaopen_snkrx_native, "snkrx_native");')
    main.write_text(text, encoding='utf8')
cmake = runtime / 'CMakeLists.txt'
text = cmake.read_text(encoding='utf8')
text = text.replace('GIT_TAG        main', 'GIT_TAG        e1b77046dd3cf1a9f61ddeb63cb39d47c844c089')
extension = '\ntarget_sources(lovepotion PRIVATE "../../native/snkrx_native.cpp")\nset_source_files_properties("../../native/snkrx_native.cpp" PROPERTIES COMPILE_OPTIONS "-O3;-ffp-contract=off")\n'
if extension not in text: text += extension
prototype_option='''
# SNKRX3DS: rejected/diagnostic entity prototypes stay out of production.
option(SNKRX_PERF5_PROTOTYPES "Build diagnostic entity prototypes" OFF)
set_property(SOURCE "../../native/snkrx_native.cpp" APPEND PROPERTY COMPILE_DEFINITIONS
    SNKRX_PERF5_PROTOTYPES=$<BOOL:${SNKRX_PERF5_PROTOTYPES}>)
'''
if prototype_option not in text: text += prototype_option
optimization_option='''
# SNKRX3DS: one switch for validated native helpers and renderer acceleration.
option(SNKRX_OPTIMIZATIONS "Build SNKRX native optimizations" ON)
target_compile_definitions(lovepotion PRIVATE
    SNKRX_OPTIMIZATIONS=$<BOOL:${SNKRX_OPTIMIZATIONS}>)
'''
if optimization_option not in text: text += optimization_option
if cmake.read_text(encoding='utf8') != text: cmake.write_text(text, encoding='utf8')
print('Prepared optional native helpers; original runtime source otherwise retained.')
