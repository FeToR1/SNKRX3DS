#pragma once
// Diagnostic dense position mirror. Lua owns objects/order; no physics or RNG
// is moved. Mirrors are rebuilt at the first query of each simulation step.
#include <unordered_map>
#include <vector>
#include <string>
#include <new>
namespace dense_separation {
struct Row { const void* object; const void* klass; std::string id; double x,y; };
struct Cloud {
    std::vector<Row> rows;
    std::unordered_map<const void*,size_t> slots;
    std::unordered_map<const void*,std::vector<size_t>> classes;
};
constexpr const char* tag="snkrx.perf5.cloud";
inline Cloud* check(lua_State* L,int index) { return static_cast<Cloud*>(luaL_checkudata(L,index,tag)); }
inline bool read(lua_State* L,int object,Row& row) {
    row.object=lua_topointer(L,object);
    lua_getfield(L,object,"id");
    if(lua_type(L,-1)!=LUA_TSTRING) { lua_pop(L,1); return false; }
    size_t size; const char* id=lua_tolstring(L,-1,&size); row.id.assign(id,size); lua_pop(L,1);
    lua_getfield(L,object,"x"); lua_getfield(L,object,"y");
    if(!lua_isnumber(L,-2) || !lua_isnumber(L,-1)) { lua_pop(L,2); return false; }
    row.x=lua_tonumber(L,-2); row.y=lua_tonumber(L,-1); lua_pop(L,2); return true;
}
inline int destroy(lua_State* L) { check(L,1)->~Cloud(); return 0; }
inline int create(lua_State* L) {
    new(lua_newuserdata(L,sizeof(Cloud))) Cloud;
    if(luaL_newmetatable(L,tag)) { lua_pushcfunction(L,destroy); lua_setfield(L,-2,"__gc"); }
    lua_setmetatable(L,-2); lua_newtable(L); lua_setfenv(L,-2); return 1;
}
inline int reset(lua_State* L) {
    auto* cloud=check(L,1); luaL_checktype(L,2,LUA_TTABLE); luaL_checktype(L,3,LUA_TTABLE);
    cloud->rows.clear(); cloud->slots.clear(); cloud->classes.clear();
    lua_newtable(L); int refs=lua_gettop(L);
    lua_getfield(L,2,"objects"); lua_getfield(L,-1,"by_class"); int byClass=lua_gettop(L);
    for(int i=1;;++i) {
        lua_rawgeti(L,3,i); if(lua_isnil(L,-1)) { lua_pop(L,1); break; }
        const void* klass=lua_topointer(L,-1);
        lua_rawget(L,byClass);
        if(lua_istable(L,-1)) {
            int list=lua_gettop(L);
            for(int j=1;;++j) {
                lua_rawgeti(L,list,j); if(lua_isnil(L,-1)) { lua_pop(L,1); break; }
                Row row; row.klass=klass;
                if(!read(L,lua_gettop(L),row)) { lua_pushboolean(L,0); return 1; }
                size_t slot=cloud->rows.size();
                cloud->slots[row.object]=slot; cloud->classes[klass].push_back(slot);
                cloud->rows.push_back(std::move(row));
                lua_rawseti(L,refs,slot+1); // Keep object identities alive until reset.
            }
        }
        lua_pop(L,1);
    }
    lua_pushvalue(L,refs); lua_setfenv(L,1); lua_pushboolean(L,1); return 1;
}
inline int move(lua_State* L) {
    auto* cloud=check(L,1); auto slot=cloud->slots.find(lua_topointer(L,2));
    bool good=slot!=cloud->slots.end() && read(L,2,cloud->rows[slot->second]);
    lua_pushboolean(L,good); return 1;
}
inline int separate(lua_State* L) {
    auto* cloud=check(L,1); luaL_checktype(L,2,LUA_TTABLE); luaL_checktype(L,4,LUA_TTABLE);
    Row self; if(!read(L,2,self)) { lua_pushboolean(L,0); return 1; }
    double radius=luaL_checknumber(L,3), range=2*radius;
    double weight=lua_toboolean(L,5) ? luaL_checknumber(L,5) : 1,fx=0,fy=0;
    for(int i=1;;++i) {
        lua_rawgeti(L,4,i); if(lua_isnil(L,-1)) { lua_pop(L,1); break; }
        auto found=cloud->classes.find(lua_topointer(L,-1)); lua_pop(L,1);
        if(found==cloud->classes.end()) continue;
        for(size_t slot:found->second) {
            const auto& other=cloud->rows[slot]; if(other.id==self.id) continue;
            double dx=self.x-other.x,dy=self.y-other.y;
            if(!(dx>-range && dx<range && dy>-range && dy<range)) continue;
            double distance=std::sqrt(dx*dx+dy*dy); if(!(distance<range)) continue;
            double nx=dx,ny=dy;
            if(!(std::abs(dx)<.0001 && std::abs(dy)<.0001)) { nx/=distance; ny/=distance; }
            double length=std::sqrt(nx*nx+ny*ny); if(length==0) continue;
            fx+=radius*(nx/length); fy+=radius*(ny/length);
        }
    }
    lua_getfield(L,2,"separation_f"); int force=lua_gettop(L);
    lua_pushnumber(L,fx*weight); lua_setfield(L,force,"x");
    lua_pushnumber(L,fy*weight); lua_setfield(L,force,"y");
    lua_pushboolean(L,1); lua_setfield(L,2,"separating"); lua_pushboolean(L,1); return 1;
}
}
