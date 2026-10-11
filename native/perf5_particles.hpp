#pragma once
// Experimental complete HitParticle step. Unsupported states fall back before
// any mutation. The original expiry callback is retained and called once.
namespace {
int particleStep(lua_State* L) {
    const double dt=luaL_checknumber(L,2);
    auto reject=[&]() { lua_settop(L,4); lua_pushboolean(L,0); return 1; };
    auto field=[&](int object,const char* key) { lua_getfield(L,object,key); return lua_gettop(L); };
    auto empty=[&](int table) { lua_pushnil(L); bool yes=!lua_next(L,table); if(!yes) lua_pop(L,2); return yes; };
    auto absent=[&](const char* key) { field(1,key); bool yes=!lua_toboolean(L,-1); lua_pop(L,1); return yes; };
    if(!absent("body") || !absent("shape")) return reject();
    int timer=field(1,"t"), triggers=field(timer,"triggers");
    lua_pushnil(L);
    if(!lua_next(L,triggers)) return reject();
    int tag=lua_gettop(L)-1, tween=lua_gettop(L);
    field(1,"_perf5Tween"); bool same=lua_rawequal(L,tween,-1); lua_pop(L,1);
    if(!same) return reject();
    lua_pushvalue(L,tag);
    if(lua_next(L,triggers)) return reject(); // Exactly one captured tween.
    field(tween,"method"); same=lua_rawequal(L,3,-1); lua_pop(L,1);
    if(!same) return reject();
    int after=field(tween,"after"); field(1,"_perf5After"); same=lua_rawequal(L,after,-1); lua_pop(L,1);
    if(!same) return reject();
    field(tween,"target"); same=lua_rawequal(L,1,-1); lua_pop(L,1);
    if(!same) return reject();
    field(tween,"type"); same=lua_isstring(L,-1) && std::string(lua_tostring(L,-1))=="tween"; lua_pop(L,1);
    if(!same) return reject();
    int source=field(tween,"source"), initial=field(tween,"initial_values");
    double from[3],to[3]; int count=0;
    const char* keys[]={"w","h","v"};
    lua_pushnil(L);
    while(lua_next(L,source)) {
        const char* key=lua_type(L,-2)==LUA_TSTRING ? lua_tostring(L,-2) : nullptr;
        int i=key && !strcmp(key,"w") ? 0 : key && !strcmp(key,"h") ? 1 : key && !strcmp(key,"v") ? 2 : -1;
        if(i<0 || !lua_isnumber(L,-1)) return reject();
        to[i]=lua_tonumber(L,-1); from[i]=number(L,initial,keys[i]); ++count; lua_pop(L,1);
    }
    if(count!=3) return reject();
    int springs=field(1,"springs"), names=field(springs,"names");
    if(lua_objlen(L,names)) return reject();
    int flashes=field(1,"flashes"), flashTimer=field(flashes,"trigger"), flashTriggers=field(flashTimer,"triggers");
    if(!empty(flashTriggers)) return reject();
    int hitfx=field(1,"hfx"), hitNames=field(hitfx,"names");
    if(lua_objlen(L,hitNames)) return reject();
    int spring=field(1,"spring");
    if(number(L,spring,"v")!=0 || number(L,spring,"x")!=number(L,spring,"target_x")) return reject();
    field(timer,"update"); same=lua_rawequal(L,4,-1); lua_pop(L,1);
    if(!same) return reject();

    // Match Trigger's order and double arithmetic, including extrapolation at
    // the first tick past duration; upstream lerp deliberately does not clamp.
    setNumber(L,timer,"time",number(L,timer,"time")+dt);
    const double elapsed=number(L,tween,"timer")+dt, delay=number(L,tween,"delay");
    setNumber(L,tween,"timer",elapsed);
    double value=(elapsed/delay)*2;
    if(value<1) value=.5*value*value*value;
    else { value=value-2; value=.5*(value*value*value+2); }
    for(int i=0;i<3;++i) setNumber(L,1,keys[i],from[i]*(1-value)+to[i]*value);
    if(elapsed>delay) {
        lua_pushvalue(L,after); lua_call(L,0,0);
        lua_pushvalue(L,tag); lua_pushnil(L); lua_rawset(L,triggers);
    }
    setNumber(L,flashTimer,"time",number(L,flashTimer,"time")+dt);
    int parent=field(hitfx,"parent");
    if(lua_toboolean(L,parent)) {
        field(parent,"dead"); bool dead=lua_toboolean(L,-1); lua_pop(L,1);
        if(dead) { lua_pushnil(L); lua_setfield(L,hitfx,"parent"); }
    }
    const double speed=number(L,1,"v"), angle=number(L,1,"r");
    setNumber(L,1,"x",number(L,1,"x")+speed*std::cos(angle)*dt);
    setNumber(L,1,"y",number(L,1,"y")+speed*std::sin(angle)*dt);
    lua_pushboolean(L,1); return 1;
}
}
