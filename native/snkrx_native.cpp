// Optional helpers linked into LÖVEPotion. Lua numbers remain doubles, and
// random consumption and arithmetic order match the upstream/optimized Lua.
#include <common/luax.hpp>
#include <objects/randomgenerator/randomgenerator.hpp>
#include <objects/body/body.hpp>
#include <cmath>
#include <3ds.h>
#include "perf5_profiler.hpp"
#include "perf5_probe.hpp"
extern "C" void snkrx_begin_frame();

namespace {
int beginFrame(lua_State*) { snkrx_begin_frame(); return 0; }
// Emulator wall clock for diagnostics; normal gameplay never calls it.
int hostTime(lua_State* L) {
    s64 ns = 0;
    if (R_FAILED(svcGetSystemInfo(&ns, 0x20000, 1)) || ns <= 0) lua_pushnil(L);
    else lua_pushnumber(L, ns/1e9);
    return 1;
}
int probe(lua_State* L) {
    if(lua_isboolean(L,1)) perf5_probe::enabled=lua_toboolean(L,1);
    lua_newtable(L);
    auto field=[&](const char* key,double value){lua_pushnumber(L,value); lua_setfield(L,-2,key);};
    field("wait_ms",1000.0*perf5_probe::wait/SYSCLOCK_ARM11);
    field("physics_ms",1000.0*perf5_probe::physics/SYSCLOCK_ARM11);
    field("callback_ms",1000.0*perf5_probe::callbacks/SYSCLOCK_ARM11);
    field("destroy_ms",1000.0*perf5_probe::destroy/SYSCLOCK_ARM11);
    field("callbacks",perf5_probe::callbackCount);
    field("draw_calls",perf5_probe::drawCalls); field("vertices",perf5_probe::vertices);
    const char* phases[] = {"b2_step_ms", "b2_collide_ms", "b2_solve_ms", "b2_init_ms", "b2_velocity_ms", "b2_position_ms", "b2_broadphase_ms", "b2_toi_ms"};
    for (int i=0; i<8; ++i) field(phases[i], perf5_probe::phases[i]);
    field("b2_bad_bodies",perf5_probe::badBodies); field("b2_max_angle",perf5_probe::maxAngle);
    field("b2_max_speed",perf5_probe::maxSpeed); field("b2_max_mass",perf5_probe::maxMass);
    field("b2_contacts",perf5_probe::maxContacts);
    perf5_probe::reset(); return 1;
}
int framebuffer(lua_State* L) {
    const char* name = luaL_checkstring(L, 1);
    gfxScreen_t screen = name[0] == 'b' ? GFX_BOTTOM : GFX_TOP;
    u16 width = 0, height = 0;
    u8* pixels = gfxGetFramebuffer(screen, GFX_LEFT, &width, &height);
    auto format = gfxGetScreenFormat(screen);
    if (format != GSP_BGR8_OES) return luaL_error(L, "Expected BGR8 framebuffer, got %d", format);
    lua_pushlstring(L, reinterpret_cast<const char*>(pixels), width*height*3);
    lua_pushinteger(L, width); lua_pushinteger(L, height);
    return 3;
}

}
#if SNKRX_OPTIMIZATIONS || SNKRX_PERF5_PROTOTYPES
#include "optimizations.hpp"
#endif
#if SNKRX_PERF5_PROTOTYPES
#include "../diagnostics/native/perf5_values.hpp"
#include "../diagnostics/native/perf5_particles.hpp"
#include "../diagnostics/native/perf5_separation.hpp"
#endif
#if SNKRX_OPTIMIZATIONS
#include "perf6.hpp"
#endif
extern "C" int luaopen_snkrx_native(lua_State* L) {
    const luaL_Reg methods[] = {{"host_time", hostTime}, {"framebuffer", framebuffer}, {nullptr, nullptr}};
    lua_newtable(L); luaL_register(L, nullptr, methods);
#if SNKRX_OPTIMIZATIONS
    registerOptimizations(L);
    perf6::registerMethods(L);
#endif
    lua_pushboolean(L, SNKRX_OPTIMIZATIONS); lua_setfield(L, -2, "optimizations");
    lua_pushcfunction(L, perf5::begin); lua_setfield(L, -2, "profile_begin");
    lua_pushcfunction(L, perf5::finish); lua_setfield(L, -2, "profile_finish");
    lua_pushcfunction(L, probe); lua_setfield(L, -2, "probe");
    lua_pushcfunction(L, beginFrame); lua_setfield(L, -2, "begin_frame");
#if SNKRX_PERF5_PROTOTYPES
    lua_pushcfunction(L, particleStep); lua_setfield(L, -2, "particle_step");
    lua_pushcfunction(L, particleValues); lua_setfield(L,-2,"particle_values");
    lua_pushcfunction(L, dense_separation::create); lua_setfield(L,-2,"cloud_create");
    lua_pushcfunction(L, dense_separation::reset); lua_setfield(L,-2,"cloud_reset");
    lua_pushcfunction(L, dense_separation::move); lua_setfield(L,-2,"cloud_move");
    lua_pushcfunction(L, dense_separation::separate); lua_setfield(L,-2,"cloud_separate");
#endif
    lua_pushliteral(L, "1"); lua_setfield(L, -2, "version");
    return 1;
}
