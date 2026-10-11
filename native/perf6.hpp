#pragma once
#include <modules/graphics_ext.hpp>
#include <objects/textbatch/textbatch.hpp>
#include <vector>
// PERF6 prototypes. Owned state is retained across ticks; no registry roots.
namespace perf6 {
inline bool batchFans=false;
struct FanScope {
    bool previous=love::Renderer<love::Console::CTR>::perf6FanBatch;
    FanScope() {love::Renderer<love::Console::CTR>::perf6FanBatch=batchFans;}
    ~FanScope() {love::Renderer<love::Console::CTR>::perf6FanBatch=previous;}
};
int setBatch(lua_State* L) {batchFans=lua_toboolean(L,1);return 0;}
struct Particle {
    double x,y,r,w,h,v,iw,ih,iv,duration,age,time,flash;
    bool active=true;
};
struct Pool { std::vector<Particle> items; std::vector<unsigned> free; };
inline Pool* pool(lua_State* L,int i) { return static_cast<Pool*>(luaL_checkudata(L,i,"SNKRX.P6Pool")); }
inline void rawnumber(lua_State* L,int i,const char* k,double v) { lua_pushstring(L,k);lua_pushnumber(L,v);lua_rawset(L,i); }
int poolGC(lua_State* L) { pool(L,1)->~Pool();return 0; }
int poolCreate(lua_State* L) {
    new(lua_newuserdata(L,sizeof(Pool))) Pool;
    if(luaL_newmetatable(L,"SNKRX.P6Pool")) {lua_pushcfunction(L,poolGC);lua_setfield(L,-2,"__gc");}
    lua_setmetatable(L,-2);return 1;
}
int poolAdd(lua_State* L) {
    auto* p=pool(L,1);Particle s{};
    double* fields[]={&s.x,&s.y,&s.r,&s.w,&s.h,&s.v,&s.duration,&s.time,&s.flash};
    for(int i=0;i<9;++i) *fields[i]=luaL_checknumber(L,2+i);
    s.iw=s.w;s.ih=s.h;s.iv=s.v;
    unsigned slot;
    if(p->free.empty()) {slot=p->items.size();p->items.push_back(s);}
    else {slot=p->free.back();p->free.pop_back();p->items[slot]=s;}
    lua_pushinteger(L,slot+1);return 1;
}
Particle& item(lua_State* L,Pool* p,int i) {
    int slot=luaL_checkinteger(L,i)-1;
    if(slot<0 || size_t(slot)>=p->items.size() || !p->items[slot].active) luaL_error(L,"Expired PERF6 particle slot");
    return p->items[slot];
}
int poolGet(lua_State* L) {
    auto& s=item(L,pool(L,1),2);
    for(double v:{s.x,s.y,s.r,s.w,s.h,s.v,s.age,s.time,s.flash,s.duration,s.iw,s.ih,s.iv}) lua_pushnumber(L,v);
    return 13;
}
int poolRelease(lua_State* L) {
    auto* p=pool(L,1);auto& s=item(L,p,2);s.active=false;p->free.push_back(luaL_checkinteger(L,2)-1);return 0;
}
inline int slot(lua_State* L,int obj) {
    lua_getfield(L,obj,"_p6Slot");int v=lua_tointeger(L,-1);lua_pop(L,1);return v;
}
inline void step(Particle& s,double dt) {
    s.time+=dt;s.flash+=dt;s.age+=dt;
    double a=(s.age/s.duration)*2;
    if(a<1) a=.5*a*a*a;else {a-=2;a=.5*(a*a*a+2);}
    s.w=s.iw*(1-a)+2*a;s.h=s.ih*(1-a)+2*a;s.v=s.iv*(1-a)+0*a;
    s.x=s.x+s.v*std::cos(s.r)*dt;s.y=s.y+s.v*std::sin(s.r)*dt;
}
int poolStepRun(lua_State* L) {
    auto* p=pool(L,1);int index=luaL_checkinteger(L,3);
    double dt=luaL_checknumber(L,4), forced=luaL_checknumber(L,5);
    for(;;++index) {
        lua_rawgeti(L,2,index);if(!lua_istable(L,-1)) {lua_pop(L,1);break;}
        int obj=lua_gettop(L),n=slot(L,obj);
        if(!n) {lua_pop(L,1);break;}
        lua_getfield(L,obj,"update");bool same=lua_rawequal(L,-1,6);lua_pop(L,1);
        if(!same) {lua_pop(L,1);break;}
        if(size_t(n)>p->items.size() || !p->items[n-1].active) return luaL_error(L,"Bad particle in run");
        auto& s=p->items[n-1];lua_getfield(L,obj,"force_update");bool force=lua_toboolean(L,-1);lua_pop(L,1);
        step(s,force?forced:dt);
        if(s.age>s.duration) {lua_pushliteral(L,"dead");lua_pushboolean(L,1);lua_rawset(L,obj);}
        lua_pop(L,1);
    }
    lua_pushinteger(L,index);return 1;
}
int poolSnapshot(lua_State* L) {
    auto* p=pool(L,1);lua_getfield(L,2,"objects");int list=lua_gettop(L);
    lua_getfield(L,2,"_cellSnapshot");
    if(!lua_istable(L,-1)) {
        lua_pop(L,1);lua_newtable(L);
        for(auto* key:{"objects","xs","ys"}) {lua_newtable(L);lua_setfield(L,-2,key);}
        lua_pushvalue(L,-1);lua_setfield(L,2,"_cellSnapshot");
    }
    int snap=lua_gettop(L);lua_getfield(L,snap,"count");int previous=lua_tointeger(L,-1);lua_pop(L,1);
    lua_getfield(L,snap,"objects");int objects=lua_gettop(L);
    lua_getfield(L,snap,"xs");int xs=lua_gettop(L);
    lua_getfield(L,snap,"ys");int ys=lua_gettop(L);
    int count=lua_objlen(L,list);
    for(int i=1;i<=count;++i) {
        lua_rawgeti(L,list,i);int obj=lua_gettop(L),n=slot(L,obj);
        double x,y;
        if(n) {x=p->items[n-1].x;y=p->items[n-1].y;}
        else {x=number(L,obj,"x");y=number(L,obj,"y");}
        lua_pushvalue(L,obj);lua_rawseti(L,objects,i);
        lua_pushnumber(L,x);lua_rawseti(L,xs,i);lua_pushnumber(L,y);lua_rawseti(L,ys,i);lua_pop(L,1);
    }
    for(int i=count+1;i<=previous;++i) for(int table:{objects,xs,ys}) {lua_pushnil(L);lua_rawseti(L,table,i);}
    rawnumber(L,snap,"count",count);
    lua_getfield(L,2,"cell_size");lua_setfield(L,snap,"cellSize");
    lua_pushboolean(L,0);lua_setfield(L,snap,"built");
    lua_newtable(L);lua_setfield(L,2,"cells");return 0;
}
using Graphics=love::Graphics<love::Console::Which>;
inline Graphics* graphics() {return love::Module::GetInstance<Graphics>(love::Module::M_GRAPHICS);}
inline Color color(lua_State* L,int i) {return Color(number(L,i,"r"),number(L,i,"g"),number(L,i,"b"),number(L,i,"a"));}
inline void push(Graphics* g,double x,double y,double r,double sx=1,double sy=1) {
    g->Push(Graphics::STACK_TRANSFORM);
    if(r==0 && sx==1 && sy==1) return;
    g->Translate(float(x),float(y));if(sx!=1 || sy!=1) g->Scale(float(sx),float(sy));
    if(r!=0) g->Rotate(float(r));
    g->Translate(float(-x),float(-y));
}
int pushTransform(lua_State* L) {push(graphics(),luaL_checknumber(L,1),luaL_checknumber(L,2),luaL_checknumber(L,3),luaL_checknumber(L,4),luaL_checknumber(L,5));return 0;}
int rectangle(lua_State* L) {
    FanScope batch;
    auto* g=graphics();Color saved=g->GetColor();g->SetColor(color(L,7));
    float x=luaL_checknumber(L,1),y=luaL_checknumber(L,2),w=luaL_checknumber(L,3),h=luaL_checknumber(L,4);
    if(lua_isnil(L,5)) g->Rectangle(Graphics::DRAW_FILL,x,y,w,h);
    else g->Rectangle(Graphics::DRAW_FILL,x,y,w,h,luaL_checknumber(L,5),luaL_checknumber(L,6));
    g->SetColor(saved);return 0;
}
int drawParticles(lua_State* L) {
    FanScope batch;
    auto* g=graphics();int index=luaL_checkinteger(L,2);Pool* p=lua_isnil(L,5)?nullptr:pool(L,5);
    Color saved=g->GetColor();Color flash=color(L,4);
    for(;;++index) {
        lua_rawgeti(L,1,index);int obj=lua_gettop(L);
        if(!lua_istable(L,obj)) {lua_pop(L,1);break;}
        bool hasMeta=lua_getmetatable(L,obj);bool match=hasMeta && lua_rawequal(L,-1,3);
        if(hasMeta) lua_pop(L,1);
        if(!match) {lua_pop(L,1);break;}
        lua_getfield(L,obj,"draw");match=lua_rawequal(L,-1,6);lua_pop(L,1);
        if(!match) {lua_pop(L,1);break;}
        lua_getfield(L,obj,"hidden");bool hidden=lua_toboolean(L,-1);lua_pop(L,1);
        if(!hidden) {
            int n=slot(L,obj);double x,y,r,w,h;
            if(p && n) {auto& s=p->items[n-1];x=s.x;y=s.y;r=s.r;w=s.w;h=s.h;}
            else {x=number(L,obj,"x");y=number(L,obj,"y");r=number(L,obj,"r");w=number(L,obj,"w");h=number(L,obj,"h");}
            lua_getfield(L,obj,"color");Color c=color(L,lua_gettop(L));lua_pop(L,1);
            lua_getfield(L,obj,"parent");
            if(lua_toboolean(L,-1)) {
                int parent=lua_gettop(L);lua_getfield(L,parent,"dead");bool dead=lua_toboolean(L,-1);lua_pop(L,1);
                if(!dead) {
                    lua_getfield(L,parent,"hfx");lua_getfield(L,-1,"hit");lua_getfield(L,-1,"f");
                    if(lua_toboolean(L,-1)) c=flash;
                    lua_pop(L,3);
                }
            }
            lua_pop(L,1);push(g,x,y,r);g->SetColor(c);
            g->Rectangle(Graphics::DRAW_FILL,float(x-w/2),float(y-h/2),float(w),float(h),2,2);
            g->Pop();g->SetColor(saved);
        }
        lua_pop(L,1);
    }
    lua_pushinteger(L,index);return 1;
}
// Packet keeps glyph textures alive via StrongReference and Lua character/color
// tables via its environment. Update actions stay in Lua; draw is one call/text.
struct Glyph {love::StrongReference<love::TextBatch> text;};
struct TextPacket {std::vector<Glyph> glyphs;};
inline TextPacket* packet(lua_State* L,int i) {return static_cast<TextPacket*>(luaL_checkudata(L,i,"SNKRX.P6Text"));}
int textGC(lua_State* L) {packet(L,1)->~TextPacket();return 0;}
int textCreate(lua_State* L) {
    auto* p=new(lua_newuserdata(L,sizeof(TextPacket))) TextPacket;
    if(luaL_newmetatable(L,"SNKRX.P6Text")) {lua_pushcfunction(L,textGC);lua_setfield(L,-2,"__gc");}
    lua_setmetatable(L,-2);lua_pushvalue(L,1);lua_setfenv(L,-2);
    for(unsigned i=1;i<=lua_objlen(L,1);++i) {
        lua_rawgeti(L,1,i);lua_rawgeti(L,-1,2);
        p->glyphs.push_back({love::StrongReference<love::TextBatch>(luax::CheckType<love::TextBatch>(L,-1))});lua_pop(L,2);
    }
    return 1;
}
int textDraw(lua_State* L) {
    auto* p=packet(L,1);auto* g=graphics();
    double x=luaL_checknumber(L,2),y=luaL_checknumber(L,3),r=luaL_checknumber(L,4),sx=luaL_checknumber(L,5),sy=luaL_checknumber(L,6);
    double w=luaL_checknumber(L,7),h=luaL_checknumber(L,8);Color white=color(L,9);
    lua_getfenv(L,1);int list=lua_gettop(L);bool outer=r!=0||sx!=1||sy!=1;
    // Validate the whole packet before emitting anything. User draw callbacks
    // and in-place character edits must retain their original Lua behavior.
    for(unsigned i=0;i<p->glyphs.size();++i) {
        lua_rawgeti(L,list,i+1);int row=lua_gettop(L);
        lua_rawgeti(L,row,1);int c=lua_gettop(L);
        lua_getfield(L,c,"character");lua_rawgeti(L,row,4);
        bool valid=lua_rawequal(L,-1,-2);lua_pop(L,2);
        lua_getfield(L,c,"_actions");int actions=lua_gettop(L);
        lua_rawgeti(L,row,5);int expected=lua_gettop(L);
        valid=valid && lua_objlen(L,actions)==lua_objlen(L,expected);
        for(unsigned j=1;valid && j<=lua_objlen(L,actions);++j) {
            lua_rawgeti(L,actions,j);lua_getfield(L,-1,"draw");
            if(!lua_toboolean(L,-1)) {lua_pop(L,1);lua_pushboolean(L,0);}
            lua_rawgeti(L,expected,j);valid=lua_rawequal(L,-1,-2);lua_pop(L,3);
        }
        lua_pop(L,4);
        if(!valid) {lua_pushboolean(L,0);return 1;}
    }
    for(unsigned i=0;i<p->glyphs.size();++i) {
        lua_rawgeti(L,list,i+1);int row=lua_gettop(L);lua_rawgeti(L,row,1);int c=lua_gettop(L);
        double cx=x+number(L,c,"x")-w/2,cy=y+number(L,c,"y")-h/2;
        auto opt=[&](const char* key,double fallback) {lua_getfield(L,c,key);double v=lua_toboolean(L,-1)?lua_tonumber(L,-1):fallback;lua_pop(L,1);return v;};
        double gsx=opt("sx",1),gsy=opt("sy",gsx);
        love::Matrix4 m(float(cx),float(cy),float(opt("r",0)),float(gsx),float(gsy),float(opt("ox",0)),float(opt("oy",0)),0,0);
        lua_rawgeti(L,row,3);if(lua_istable(L,-1))g->SetColor(color(L,lua_gettop(L)));lua_pop(L,1);
        if(outer)push(g,x,y,r,sx,sy);
        g->Draw(p->glyphs[i].text.Get(),m);if(outer)g->Pop();g->SetColor(white);lua_pop(L,2);
    }
    lua_pushboolean(L,1);return 1;
}
template<int (*Function)(lua_State*)> int guarded(lua_State* L) {
    int result=0;luax::CatchException(L,[&]() {result=Function(L);});return result;
}
void registerMethods(lua_State* L) {
    lua_pushcfunction(L,setBatch);lua_setfield(L,-2,"p6_batch");
    const luaL_Reg methods[]={{"p6_pool",guarded<poolCreate>},{"p6_add",guarded<poolAdd>},{"p6_get",guarded<poolGet>},{"p6_release",guarded<poolRelease>},{"p6_step_run",guarded<poolStepRun>},{"p6_snapshot",guarded<poolSnapshot>},{"p6_draw_run",guarded<drawParticles>},{"p6_push",guarded<pushTransform>},{"p6_rect",guarded<rectangle>},{"p6_text",guarded<textCreate>},{"p6_text_draw",guarded<textDraw>},{nullptr,nullptr}};
    luaL_register(L,nullptr,methods);
}
}
