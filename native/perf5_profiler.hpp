#pragma once
// Opt-in diagnostic profiler. Hook overhead is counted separately; disabled
// production pays no hook/allocator calls. Times use emulated system ticks.
#include <array>
#include <unordered_map>
#include <vector>
#include <string>

namespace perf5 {
struct Node { std::string source,name,kind; int line=0,ref=0; uint64_t calls=0,samples=0,inclusive=0,exclusive=0; };
struct Entry { size_t node; uint64_t start,children,overhead; };
struct Edge { uint64_t calls=0,ticks=0; };
inline std::vector<Node> nodes;
inline std::unordered_map<const void*,size_t> indices;
inline std::unordered_map<uint64_t,Edge> edges;
inline std::vector<Entry> stack;
inline uint64_t overhead=0,allocations=0,frees=0,reallocations=0,allocatedBytes=0;
inline lua_Alloc originalAllocator=nullptr;
inline void* allocatorData=nullptr;
inline bool running=false,sampling=false;
inline void* allocation(void* data,void* ptr,size_t before,size_t after) {
    if (running) {
        if (!after && ptr) ++frees;
        else if (!ptr && after) { ++allocations; allocatedBytes+=after; }
        else if (after!=before) { ++reallocations; if(after>before) allocatedBytes+=after-before; }
    }
    return originalAllocator(data,ptr,before,after);
}
inline size_t identify(lua_State* L,lua_Debug* ar) {
    lua_getinfo(L,"fnS",ar);
    const void* function=lua_topointer(L,-1);
    auto found=indices.find(function);
    if(found!=indices.end()) { lua_pop(L,1); return found->second; }
    size_t id=nodes.size();
    Node node; node.source=ar->short_src; node.name=ar->name ? ar->name : "?";
    node.kind=ar->what ? ar->what : "?"; node.line=ar->linedefined;
    node.ref=luaL_ref(L,LUA_REGISTRYINDEX); nodes.push_back(node); indices[function]=id;
    return id;
}
inline void hook(lua_State* L,lua_Debug* ar) {
    uint64_t begin=svcGetSystemTick();
    if(ar->event==LUA_HOOKCOUNT) {
        lua_Debug top;
        if(lua_getstack(L,0,&top)) ++nodes[identify(L,&top)].samples;
    } else if(ar->event==LUA_HOOKCALL) {
        size_t id=identify(L,ar); ++nodes[id].calls;
        if(!stack.empty()) ++edges[(uint64_t(stack.back().node)<<32)|id].calls;
        uint64_t end=svcGetSystemTick(); overhead+=end-begin;
        stack.push_back({id,end,0,overhead}); return;
    } else if((ar->event==LUA_HOOKRET || ar->event==LUA_HOOKTAILRET) && !stack.empty()) {
        Entry e=stack.back(); stack.pop_back();
        uint64_t inclusive=begin-e.start-(overhead-e.overhead);
        Node& n=nodes[e.node]; n.inclusive+=inclusive;
        n.exclusive+=inclusive>=e.children ? inclusive-e.children : 0;
        if(!stack.empty()) {
            stack.back().children+=inclusive;
            edges[(uint64_t(stack.back().node)<<32)|e.node].ticks+=inclusive;
        }
    }
    overhead+=svcGetSystemTick()-begin;
}
inline int begin(lua_State* L) {
    lua_sethook(L,nullptr,0,0);
    for(const auto& n:nodes) luaL_unref(L,LUA_REGISTRYINDEX,n.ref);
    nodes.clear(); indices.clear(); edges.clear(); stack.clear();
    nodes.reserve(2048); stack.reserve(256);
    overhead=allocations=frees=reallocations=allocatedBytes=0;
    const char* mode=luaL_optstring(L,1,"calls"); sampling=std::string(mode)=="sample";
    originalAllocator=lua_getallocf(L,&allocatorData);
    lua_setallocf(L,allocation,allocatorData); running=true;
    lua_sethook(L,hook,sampling ? LUA_MASKCOUNT : LUA_MASKCALL|LUA_MASKRET,sampling ? luaL_optint(L,2,5000) : 0);
    return 0;
}
inline int finish(lua_State* L) {
    lua_sethook(L,nullptr,0,0); running=false;
    if(originalAllocator) { lua_setallocf(L,originalAllocator,allocatorData); originalAllocator=nullptr; }
    lua_newtable(L); int out=lua_gettop(L);
    auto field=[&](const char* key,double value) { lua_pushnumber(L,value); lua_setfield(L,out,key); };
    field("hook_ms",1000.0*overhead/SYSCLOCK_ARM11); field("allocations",allocations);
    field("frees",frees); field("reallocations",reallocations); field("allocated_bytes",allocatedBytes);
    lua_newtable(L);
    for(size_t i=0;i<nodes.size();++i) {
        const auto& n=nodes[i]; lua_newtable(L);
        lua_pushstring(L,n.source.c_str()); lua_setfield(L,-2,"source");
        lua_pushstring(L,n.name.c_str()); lua_setfield(L,-2,"name");
        lua_pushstring(L,n.kind.c_str()); lua_setfield(L,-2,"kind");
        lua_pushinteger(L,n.line); lua_setfield(L,-2,"line");
        lua_pushnumber(L,n.calls); lua_setfield(L,-2,"calls");
        lua_pushnumber(L,n.samples); lua_setfield(L,-2,"samples");
        lua_pushnumber(L,1000.0*n.inclusive/SYSCLOCK_ARM11); lua_setfield(L,-2,"inclusive_ms");
        lua_pushnumber(L,1000.0*n.exclusive/SYSCLOCK_ARM11); lua_setfield(L,-2,"exclusive_ms");
        lua_rawseti(L,-2,i+1);
    }
    lua_setfield(L,out,"nodes");
    lua_newtable(L); int i=0;
    for(const auto& pair:edges) {
        lua_newtable(L);
        lua_pushinteger(L,(pair.first>>32)+1); lua_setfield(L,-2,"parent");
        lua_pushinteger(L,(pair.first&0xffffffff)+1); lua_setfield(L,-2,"child");
        lua_pushnumber(L,pair.second.calls); lua_setfield(L,-2,"calls");
        lua_pushnumber(L,1000.0*pair.second.ticks/SYSCLOCK_ARM11); lua_setfield(L,-2,"inclusive_ms");
        lua_rawseti(L,-2,++i);
    }
    lua_setfield(L,out,"edges"); return 1;
}
}
