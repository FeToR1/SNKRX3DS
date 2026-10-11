// Independent diagnostic: no Lua, game code, or writes to physical firmware.
#include <3ds.h>
#include <citro2d.h>
#include <stdio.h>
#include <sys/stat.h>

#define N 180
#define MODES 7
static double guest(void) { return (double)svcGetSystemTick()/SYSCLOCK_ARM11; }
static double host(void) {
    s64 ns = 0;
    return R_SUCCEEDED(svcGetSystemInfo(&ns, 0x20000, 1)) ? ns/1e9 : 0;
}
typedef struct { double guest_ms, host_ms, wait_ms, draw_ms, present_ms; } Row;
static Row rows[MODES][N];

int main(void) {
    osSetSpeedupEnable(true);
    gfxInitDefault(); gfxSet3D(false);
    if (R_FAILED(romfsInit())) return 1;
    if (!C3D_Init(C3D_DEFAULT_CMDBUF_SIZE) || !C2D_Init(C2D_DEFAULT_MAX_OBJECTS)) return 1;
    C2D_Prepare();
    C3D_RenderTarget *top = C2D_CreateScreenTarget(GFX_TOP, GFX_LEFT);
    C3D_RenderTarget *bottom = C2D_CreateScreenTarget(GFX_BOTTOM, GFX_LEFT);
    const char* names[] = {"framebuffer", "citro2d-empty", "citro2d-128-rects", "citro2d-512-rects", "citro2d-128-texts", "citro2d-128-sprites", "citro2d-128-particles"};
    C3D_Tex texture;
    FILE* asset=fopen("romfs:/icon.t3x","rb"); if (!asset) return 1;
    Tex3DS_Texture atlas=Tex3DS_TextureImportStdio(asset,&texture,NULL,false); fclose(asset);
    if (!atlas) return 1;
    C2D_Image image={&texture,Tex3DS_GetSubTexture(atlas,0)};
    C2D_TextBuf buf = C2D_TextBufNew(32);
    C2D_Text text; C2D_TextParse(&text, buf, "SNKRX"); C2D_TextOptimize(&text);
    for (int mode=0; mode<MODES; ++mode) {
        double previous_g=guest(), previous_h=host();
        for (int i=-30; i<N && aptMainLoop(); ++i) {
            double start=guest(), drawn, waited=start;
            if (mode==0) {
                gfxFlushBuffers(); gfxSwapBuffers(); drawn=guest(); gspWaitForVBlank();
            } else {
                C3D_FrameBegin(C3D_FRAME_SYNCDRAW);
                waited=guest();
                C2D_TargetClear(top,C2D_Color32(12,12,18,255)); C2D_SceneBegin(top);
                int count = mode==3 ? 512 : mode>=2 ? 128 : 0;
                for (int j=0;j<count;++j) {
                    float x=(j%25)*15, y=((j/25)%15)*15;
                    if (mode==5) C2D_DrawImageAt(image,x,y,0,NULL,8.0f/image.subtex->width,8.0f/image.subtex->height);
                    else if (mode==6) C2D_DrawImageAtRotated(image,x+4,y+2,0,(j+1)/7.0f+(i+30)/120.0f,NULL,8.0f/image.subtex->width,4.0f/image.subtex->height);
                    else if (mode==4) C2D_DrawText(&text,0,x,y,0,0.35,0.35);
                    else C2D_DrawRectSolid(x,y,0,8,8,C2D_Color32(40,200,160,255));
                }
                C2D_TargetClear(bottom,C2D_Color32(12,12,18,255)); C2D_SceneBegin(bottom);
                drawn=guest(); C3D_FrameEnd(0);
            }
            double ended_g=guest(), ended_h=host();
            if (i>=0) rows[mode][i]=(Row){1000*(ended_g-previous_g),1000*(ended_h-previous_h),1000*(waited-start),1000*(drawn-waited),1000*(ended_g-drawn)};
            previous_g=ended_g; previous_h=ended_h;
        }
    }
    mkdir("sdmc:/snkrx3ds-perf5",0777);
    FILE* out=fopen("sdmc:/snkrx3ds-perf5/native.csv","w");
    if (out) {
        fprintf(out,"mode,frame,guest_ms,host_ms,wait_ms,draw_ms,present_ms\n");
        for (int m=0;m<MODES;++m) for (int i=0;i<N;++i)
            fprintf(out,"%s,%d,%.6f,%.6f,%.6f,%.6f,%.6f\n",names[m],i,rows[m][i].guest_ms,rows[m][i].host_ms,rows[m][i].wait_ms,rows[m][i].draw_ms,rows[m][i].present_ms);
        fclose(out);
    }
    out=fopen("sdmc:/snkrx3ds-perf5/native-status.txt","w");
    if(out) { fprintf(out,"complete\n"); fclose(out); }
    Tex3DS_TextureFree(atlas); C3D_TexDelete(&texture);
    C2D_TextBufDelete(buf); C2D_Fini(); C3D_Fini(); romfsExit(); gfxExit(); return 0;
}
