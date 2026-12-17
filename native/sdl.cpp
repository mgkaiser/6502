#define SDL_MAIN_HANDLED
#include <SDL.h>
#include "Vtop.h"
#include "Vtop___024root.h"
#include "verilated.h"
#include <array>
#include <deque>
#include <cstdint>
#include <iostream>

int main(int argc, char** argv) {
    SDL_SetMainReady();
    if (SDL_Init(SDL_INIT_VIDEO | SDL_INIT_EVENTS) != 0) {
        std::cerr << SDL_GetError() << '\n'; return 1;
    }
    SDL_Window* window = SDL_CreateWindow("MGK-1", SDL_WINDOWPOS_CENTERED,
        SDL_WINDOWPOS_CENTERED, 768, 720, SDL_WINDOW_RESIZABLE);
    SDL_Renderer* renderer = window ? SDL_CreateRenderer(window, -1, 0) : nullptr;
    if (!renderer && window) renderer = SDL_CreateRenderer(window, -1, SDL_RENDERER_SOFTWARE);
    SDL_Texture* texture = renderer ? SDL_CreateTexture(renderer, SDL_PIXELFORMAT_ABGR8888,
        SDL_TEXTUREACCESS_STREAMING, 256, 240) : nullptr;
    if (!texture) {
        std::cerr << SDL_GetError() << '\n';
        if (renderer) SDL_DestroyRenderer(renderer);
        if (window) SDL_DestroyWindow(window);
        SDL_Quit(); return 1;
    }
    SDL_RenderSetLogicalSize(renderer, 256, 240);
    SDL_SetHint(SDL_HINT_RENDER_SCALE_QUALITY, "0");
    SDL_StartTextInput();
    VerilatedContext context;
    context.commandArgs(argc, argv);
    Vtop machine{&context};
    auto tick = [&]() {
        machine.clk = 0; machine.eval(); context.timeInc(1);
        machine.clk = 1; machine.eval(); context.timeInc(1);
    };
    machine.keycode = 0; machine.reset = 1;
    for (int i=0; i<100; ++i) tick();
    machine.reset = 0;
    std::array<std::uint32_t, 256*240> pixels{};
    std::deque<unsigned char> keys;
    bool running = true, active = false, release = false;
    SDL_SetTextureBlendMode(texture, SDL_BLENDMODE_NONE);
    int previous_y = -1;
    unsigned frame_count = 0;
    unsigned indexed = 0;
    int last_mode = -1;
    while (running && !context.gotFinish()) {
        SDL_Event e;
        while (SDL_PollEvent(&e)) {
            if (e.type == SDL_QUIT) running = false;
            if (e.type == SDL_TEXTINPUT) {
                for (const unsigned char* p = reinterpret_cast<const unsigned char*>(e.text.text); *p; ++p)
                    if (*p >= 32 && *p < 127 && keys.size() < 256) keys.push_back(*p);
            }
            if (e.type == SDL_KEYDOWN) {
                int code = 0;
                switch(e.key.keysym.sym) {
                    case SDLK_RETURN: case SDLK_KP_ENTER: code=13; break;
                    case SDLK_BACKSPACE: code=8; break;
                    case SDLK_ESCAPE: code=27; break;
                    case SDLK_UP: code=0x0b; break;
                    case SDLK_DOWN: code=0x0a; break;
                    case SDLK_LEFT: code=0x1d; break;
                    case SDLK_RIGHT: code=0x1e; break;
                    case SDLK_c: if(e.key.keysym.mod & KMOD_CTRL) code=3; break;
                    default: break;
                }
                if (code && keys.size() < 256) keys.push_back(code);
            }
        }
        for (int i=0; running && i<4096 && !context.gotFinish(); ++i) {
            if (release) { machine.keycode=0; release=false; }
            else if (!active && !keys.empty()) { machine.keycode=0x80 | keys.front(); active=true; }
            tick();
            if (active && machine.keystrobe) {
                keys.pop_front(); active=false; release=true;
            }
            const unsigned x = machine.rootp->top__DOT__native_x;
            const unsigned y = machine.rootp->top__DOT__native_y;
            if (x < 256 && y < 240) {
                pixels[y*256+x] = machine.rgb | 0xff000000u;
#ifndef MGK1_NO_DIAGNOSTICS
                indexed += machine.rootp->top__DOT__native_index != 0;
#endif
            }
            if (y == 240 && previous_y == 239) {
                if (SDL_UpdateTexture(texture, nullptr, pixels.data(), 256*sizeof(std::uint32_t)) != 0 ||
                    SDL_RenderClear(renderer) != 0 || SDL_RenderCopy(renderer, texture, nullptr, nullptr) != 0) {
                    std::cerr << SDL_GetError() << '\n'; running = false; break;
                }
                SDL_RenderPresent(renderer);
#ifndef MGK1_NO_DIAGNOSTICS
                if (++frame_count <= 5 || frame_count % 60 == 0 || last_mode != machine.rootp->top__DOT__native_mode) {
                    unsigned lit = 0;
                    for (auto pixel : pixels) lit += (pixel & 0xffffffu) != 0;
                    std::cerr << "Frame " << frame_count << ": " << lit << " nonblack pixels, indexed=" << indexed
                              << " mode=" << unsigned(machine.rootp->top__DOT__native_mode)
                              << " base=$" << std::hex << machine.rootp->top__DOT__native_base
                              << " VRAM[$10000]=$" << unsigned(machine.rootp->top__DOT__native_first)
                              << " palette1=$" << machine.rootp->top__DOT__native_palette1 << std::dec << "\n";
                }
                indexed = 0;
                last_mode = machine.rootp->top__DOT__native_mode;
#endif
            }
            previous_y = y;
        }
    }
    machine.final();
    SDL_StopTextInput();
    SDL_DestroyTexture(texture); SDL_DestroyRenderer(renderer); SDL_DestroyWindow(window);
    SDL_Quit(); return 0;
}
