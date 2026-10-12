#include <3ds.h>
#include <stdio.h>

static void draw_screen_border(const PrintConsole *console, u16 color)
{
    const int width = console->consoleWidth * 8;
    const int height = console->consoleHeight * 8;
    const int thickness = 3;

    // libctru consoles use RGB565 framebuffers stored in rotated columns.
    for (int x = 0; x < width; ++x) {
        for (int edge = 0; edge < thickness; ++edge) {
            console->frameBuffer[x * height + edge] = color;
            console->frameBuffer[x * height + height - 1 - edge] = color;
        }
    }
    for (int y = 0; y < height; ++y) {
        for (int edge = 0; edge < thickness; ++edge) {
            console->frameBuffer[edge * height + y] = color;
            console->frameBuffer[(width - 1 - edge) * height + y] = color;
        }
    }
}

int main(void)
{
    PrintConsole top;
    PrintConsole bottom;
    bool is_new_3ds = false;

    gfxInitDefault();
    gfxSet3D(false);
    consoleInit(GFX_TOP, &top);
    consoleInit(GFX_BOTTOM, &bottom);
    APT_CheckNew3DS(&is_new_3ds);

    // Keep text and status-line clearing inside the screen borders.
    consoleSetWindow(&top, 3, 3, top.consoleWidth - 4, top.consoleHeight - 4);
    consoleSetWindow(&bottom, 3, 3, bottom.consoleWidth - 4, bottom.consoleHeight - 4);
    draw_screen_border(&top, 0x07FF);
    draw_screen_border(&bottom, 0xFFE0);

    consoleSelect(&top);
    printf(CONSOLE_CYAN "TOP SCREEN - 400 x 240" CONSOLE_RESET "\n\n");
    printf("SNKRX 3DS - bootstrap\n\n");
    printf("Top screen: future arena\n");
    printf("Hardware: %s\n", is_new_3ds ? "New 3DS family" : "original 3DS family");
    printf("\nBuild and input test only.\n");
    printf("SNKRX gameplay is not loaded yet.\n");

    consoleSelect(&bottom);
    printf(CONSOLE_YELLOW "BOTTOM SCREEN - 320 x 240" CONSOLE_RESET "\n\n");
    printf("Bottom screen: future team / shop\n\n");
    printf("Hold Left / Right, A or B.\n");
    printf("Move the Circle Pad; touch here.\n");
    printf("START: return to Homebrew Launcher\n");

    while (aptMainLoop()) {
        hidScanInput();
        if (hidKeysDown() & KEY_START) {
            break;
        }

        const u32 held = hidKeysHeld();
        circlePosition circle;
        touchPosition touch;
        hidCircleRead(&circle);
        hidTouchRead(&touch);

        consoleSelect(&bottom);
        // Fixed rows keep the status readable without scrolling.
        printf("\x1b[10;1HLeft: %s  Right: %s\x1b[K",
               held & KEY_DLEFT ? "ON " : "off",
               held & KEY_DRIGHT ? "ON " : "off");
        printf("\x1b[11;1HA: %s  B: %s\x1b[K",
               held & KEY_A ? "ON " : "off",
               held & KEY_B ? "ON " : "off");
        printf("\x1b[12;1HCircle Pad: %4d, %4d\x1b[K", circle.dx, circle.dy);
        if (held & KEY_TOUCH) {
            printf("\x1b[13;1HTouch: %3u, %3u\x1b[K",
                   (unsigned)touch.px, (unsigned)touch.py);
        } else {
            printf("\x1b[13;1HTouch: released\x1b[K");
        }

        gfxFlushBuffers();
        gfxSwapBuffers();
        gspWaitForVBlank();
    }

    gfxExit();
    return 0;
}
