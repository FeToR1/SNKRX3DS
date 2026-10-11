#pragma once
namespace {
// One scalar packet for a complete standard HitParticle tween/movement step.
// Guards and observable timer/callback state stay in the faster Lua interpreter.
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
}
