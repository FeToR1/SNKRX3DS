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
// One scalar packet for a complete standard HitParticle tween/movement step.
// Guards and observable timer/callback state stay in the faster Lua interpreter.
#if SNKRX_PERF5_PROTOTYPES
int particleValues(lua_State* L) {
    const double dt=luaL_checknumber(L,1),x=luaL_checknumber(L,2),y=luaL_checknumber(L,3),r=luaL_checknumber(L,4);
    double value=luaL_checknumber(L,5)*2;
    if(value<1) value=.5*value*value*value;
    else { value-=2; value=.5*(value*value*value+2); }
    double values[3];
    for(int i=0;i<3;++i) values[i]=luaL_checknumber(L,6+i)*(1-value)+luaL_checknumber(L,9+i)*value;
    lua_pushnumber(L,x+values[2]*std::cos(r)*dt); lua_pushnumber(L,y+values[2]*std::sin(r)*dt);
    for(double v:values) lua_pushnumber(L,v);
    return 5;
}
#endif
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
double number(lua_State* L, int object, const char* key) {
    lua_getfield(L, object, key);
    double n = luaL_checknumber(L, -1);
    lua_pop(L, 1);
    return n;
}
void setNumber(lua_State* L, int object, const char* key, double n) {
    lua_pushnumber(L, n); lua_setfield(L, object, key);
}
double optional(lua_State* L, int index, double fallback) {
    return lua_toboolean(L, index) ? luaL_checknumber(L, index) : fallback;
}
int uid(lua_State* L) {
    auto* generator = luax::CheckType<love::RandomGenerator>(L, 1);
    const char pattern[] = "xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx";
    const char hex[] = "0123456789abcdef";
    char out[sizeof(pattern)];
    for (unsigned i = 0; i < sizeof(pattern); ++i) {
        char c = pattern[i];
        if (c == 'x' || c == 'y') {
            int r = static_cast<int>(std::floor(generator->Random()*16));
            // Upstream converts to a 1-based string index; convert back here.
            if (c == 'y') r = (r % 4) + 8;
            out[i] = hex[r];
        } else out[i] = c;
    }
    lua_pushlstring(L, out, sizeof(pattern)-1);
    return 1;
}
int wander(lua_State* L) {
    luaL_checktype(L, 1, LUA_TTABLE);
    auto* generator = luax::CheckType<love::RandomGenerator>(L, 6);
    double radius = optional(L, 2, 40), distance = optional(L, 3, 40);
    double jitter = optional(L, 4, 20), weight = optional(L, 5, 1);
    double rx = (generator->Random()*2 - 1)*jitter;
    double ry = (generator->Random()*2 - 1)*jitter;
    lua_getfield(L, 1, "wander_target"); int target = lua_gettop(L);
    double tx = number(L, target, "x") + rx, ty = number(L, target, "y") + ry;
    if (!(tx > -.0001 && tx < .0001 && ty > -.0001 && ty < .0001)) {
        double inverse = 1/std::sqrt(tx*tx + ty*ty);
        tx *= inverse; ty *= inverse;
    }
    tx *= radius; ty *= radius;
    setNumber(L, target, "x", tx); setNumber(L, target, "y", ty);
    lua_getfield(L, 1, "heading"); int heading = lua_gettop(L);
    lua_getfield(L, 1, "side"); int side = lua_gettop(L);
    double x = number(L, 1, "x"), y = number(L, 1, "y");
    double wx = number(L, heading, "x")*(tx + distance) + number(L, side, "x")*ty + x;
    double wy = number(L, heading, "y")*(tx + distance) + number(L, side, "y")*ty + y;
    lua_getfield(L, 1, "wander_f"); int force = lua_gettop(L);
    setNumber(L, force, "x", (wx-x)*weight); setNumber(L, force, "y", (wy-y)*weight);
    lua_pushboolean(L, 1); lua_setfield(L, 1, "wandering");
    return 0;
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
int rectangle(lua_State* L) {
    luaL_checktype(L, 1, LUA_TTABLE);
    auto* body = luax::CheckType<love::Body>(L, 2);
    luaL_checktype(L, 3, LUA_TTABLE);
    double x = luaL_checknumber(L, 4), y = luaL_checknumber(L, 5);
    double xs[4], ys[4];
    double cx = 0, cy = 0;
    for (int i = 0; i < 4; ++i) {
        lua_rawgeti(L, 3, 2*i+1); float px = luaL_checknumber(L, -1); lua_pop(L, 1);
        lua_rawgeti(L, 3, 2*i+2); float py = luaL_checknumber(L, -1); lua_pop(L, 1);
        float wx, wy; body->GetWorldPoint(px, py, wx, wy);
        xs[i] = wx; ys[i] = wy; cx += xs[i]; cy += ys[i];
    }
    setNumber(L, 1, "cx", cx/4); setNumber(L, 1, "cy", cy/4);
    double dx = 0, dy = 0;
    lua_getfield(L, 1, "x"); lua_getfield(L, 1, "y");
    if (lua_toboolean(L, -2) && lua_toboolean(L, -1)) {
        dx = x-luaL_checknumber(L, -2); dy = y-luaL_checknumber(L, -1);
    }
    lua_pop(L, 2);
    lua_getfield(L, 1, "vertices");
    if (!lua_istable(L, -1) || lua_objlen(L, -1) != 8) {
        lua_pop(L, 1); lua_createtable(L, 8, 0);
        lua_pushvalue(L, -1); lua_setfield(L, 1, "vertices");
    }
    int vertices = lua_gettop(L);
    for (int i = 0; i < 4; ++i) {
        lua_pushnumber(L, xs[i]+dx); lua_rawseti(L, vertices, 2*i+1);
        lua_pushnumber(L, ys[i]+dy); lua_rawseti(L, vertices, 2*i+2);
    }
    setNumber(L, 1, "x", x); setNumber(L, 1, "y", y);
    lua_pushboolean(L, 1); return 1;
}
void accumulate(lua_State* L, int object, int id, double x, double y, double radius, double& fx, double& fy) {
    lua_getfield(L, object, "id"); bool other = !lua_rawequal(L, -1, id); lua_pop(L, 1);
    if (!other) return;
    double dx = x-number(L, object, "x"), range = 2*radius;
    if (!(dx > -range && dx < range)) return;
    double dy = y-number(L, object, "y");
    if (!(dy > -range && dy < range) || !(std::sqrt(dx*dx + dy*dy) < range)) return;
    double nx = dx, ny = dy;
    if (!(std::abs(dx) < .0001 && std::abs(dy) < .0001)) {
        double length = std::sqrt(dx*dx + dy*dy); nx /= length; ny /= length;
    }
    double length = std::sqrt(nx*nx + ny*ny);
    // Coincident enemies have no separation direction. Feeding 0/0 into
    // Box2D corrupts their bodies and makes continuous collision pathological.
    if (length == 0) return;
    fx += radius*(nx/length); fy += radius*(ny/length);
}
int separate(lua_State* L) {
    luaL_checktype(L, 1, LUA_TTABLE); luaL_checktype(L, 3, LUA_TTABLE);
    double radius = luaL_checknumber(L, 2), weight = optional(L, 4, 1);
    double x = number(L, 1, "x"), y = number(L, 1, "y"), fx = 0, fy = 0;
    bool flat = lua_toboolean(L, 5);
    lua_getfield(L, 1, "id"); int id = lua_gettop(L);
    int classes = 0;
    if (!flat) {
        lua_getfield(L, 1, "group"); lua_getfield(L, -1, "objects");
        lua_getfield(L, -1, "by_class"); classes = lua_gettop(L);
    }
    for (int i = 1;; ++i) {
        lua_rawgeti(L, 3, i);
        if (lua_isnil(L, -1)) { lua_pop(L, 1); break; }
        if (flat) accumulate(L, lua_gettop(L), id, x, y, radius, fx, fy);
        else {
            lua_rawget(L, classes);
            if (lua_istable(L, -1)) {
                int list = lua_gettop(L);
                for (int j = 1;; ++j) {
                    lua_rawgeti(L, list, j);
                    if (lua_isnil(L, -1)) { lua_pop(L, 1); break; }
                    accumulate(L, lua_gettop(L), id, x, y, radius, fx, fy); lua_pop(L, 1);
                }
            }
        }
        lua_pop(L, 1);
    }
    lua_getfield(L, 1, "separation_f"); int force = lua_gettop(L);
    setNumber(L, force, "x", fx*weight); setNumber(L, force, "y", fy*weight);
    lua_pushboolean(L, 1); lua_setfield(L, 1, "separating");
    return 0;
}
int steeringForce(lua_State* L) {
    const char* flags[] = {"seeking", "fleeing", "pursuing", "evading", "wandering", "path_following", "separating", "aligning", "cohesing"};
    const char* vectors[] = {"seek_f", "flee_f", "pursuit_f", "evade_f", "wander_f", "path_follow_f", "separation_f", "alignment_f", "cohesion_f"};
    double x = 0, y = 0;
    for (int i = 0; i < 9; ++i) {
        lua_getfield(L, 1, flags[i]); bool enabled = lua_toboolean(L, -1); lua_pop(L, 1);
        if (enabled) {
            lua_getfield(L, 1, vectors[i]); int vector = lua_gettop(L);
            x += number(L, vector, "x"); y += number(L, vector, "y"); lua_pop(L, 1);
        }
        lua_pushboolean(L, 0); lua_setfield(L, 1, flags[i]);
    }
    double max = number(L, 1, "max_f"), scale = x == 0 && y == 0 ? 1 : max*max/(x*x + y*y);
    scale = scale > 1 ? 1 : std::sqrt(scale);
    lua_getfield(L, 1, "steering_force"); int force = lua_gettop(L);
    setNumber(L, force, "x", x*scale); setNumber(L, force, "y", y*scale);
    return 1;
}
int steeringUpdate(lua_State* L) {
    auto* body = luax::CheckType<love::Body>(L, 2);
    steeringForce(L); // leaves the reused steering_force on the stack
    double mass = number(L, 1, "mass");
    int steering = lua_gettop(L);
    double sx = number(L, steering, "x")/mass, sy = number(L, steering, "y")/mass;
    setNumber(L, steering, "x", sx); setNumber(L, steering, "y", sy);
    double ax[2], ay[2];
    const char* enabled[] = {"applying_force", "applying_impulse"};
    const char* source[] = {"apply_force_f", "apply_impulse_f"};
    const char* target[] = {"applied_force", "applied_impulse"};
    for (int i = 0; i < 2; ++i) {
        lua_getfield(L, 1, enabled[i]); bool active = lua_toboolean(L, -1); lua_pop(L, 1);
        ax[i] = ay[i] = 0;
        if (active) {
            lua_getfield(L, 1, source[i]); int vector = lua_gettop(L);
            ax[i] = 0+number(L, vector, "x"); ay[i] = 0+number(L, vector, "y"); lua_pop(L, 1);
        }
        ax[i] /= mass; ay[i] /= mass;
        lua_getfield(L, 1, target[i]); int vector = lua_gettop(L);
        setNumber(L, vector, "x", ax[i]); setNumber(L, vector, "y", ay[i]); lua_pop(L, 1);
    }
    body->ApplyForce(static_cast<float>(sx+ax[0]), static_cast<float>(sy+ay[0]),
                     static_cast<float>(number(L, 1, "x")), static_cast<float>(number(L, 1, "y")), true);
    float rawX, rawY; body->GetLinearVelocity(rawX, rawY);
    double vx = rawX, vy = rawY, max = number(L, 1, "max_v");
    double scale = vx == 0 && vy == 0 ? 1 : max*max/(vx*vx+vy*vy); scale = scale > 1 ? 1 : std::sqrt(scale);
    vx *= scale; vy *= scale;
    body->SetLinearVelocity(static_cast<float>(vx+ax[1]), static_cast<float>(vy+ay[1]));
    if (vx*vx+vy*vy > .00001) {
        double inverse = 1/std::sqrt(vx*vx+vy*vy), hx = vx*inverse, hy = vy*inverse;
        lua_getfield(L, 1, "heading"); int heading = lua_gettop(L);
        setNumber(L, heading, "x", hx); setNumber(L, heading, "y", hy);
        lua_getfield(L, 1, "side"); int side = lua_gettop(L);
        setNumber(L, side, "x", -hy); setNumber(L, side, "y", hx);
    }
    lua_getfield(L, 1, "apply_force_f"); int force = lua_gettop(L);
    setNumber(L, force, "x", 0); setNumber(L, force, "y", 0);
    return 0;
}

}
#if SNKRX_PERF5_PROTOTYPES
#include "perf5_particles.hpp"
#include "perf5_separation.hpp"
#endif
#include "perf6.hpp"
extern "C" int luaopen_snkrx_native(lua_State* L) {
    const luaL_Reg methods[] = {{"host_time", hostTime}, {"uid", uid}, {"wander", wander}, {"rectangle", rectangle}, {"separate", separate}, {"steering_force", steeringForce}, {"steering_update", steeringUpdate}, {"framebuffer", framebuffer}, {nullptr, nullptr}};
    lua_newtable(L); luaL_register(L, nullptr, methods);
    perf6::registerMethods(L);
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
