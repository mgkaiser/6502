#define SDL_MAIN_HANDLED
#include <SDL.h>
#include "Vtop.h"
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
    // Sync outputs are active high and registered one cycle behind beam counters.
    // HSYNC falls at beam x=287; VSYNC falls on line 257 at x=1.
    int x = 0, y = 0;
    bool locked = false;
    bool hs = machine.hsync, vs = machine.vsync;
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
            if (locked && ++x == 309) { x=0; if (++y == 262) y=0; }
            if (hs && !machine.hsync && locked) x=287;
            if (vs && !machine.vsync) {
                if (locked) {
                    SDL_UpdateTexture(texture, nullptr, pixels.data(), 256*sizeof(std::uint32_t));
                    SDL_RenderClear(renderer);
                    SDL_RenderCopy(renderer, texture, nullptr, nullptr);
                    SDL_RenderPresent(renderer);
                }
                x=1; y=257; locked=true;
            }
            hs=machine.hsync; vs=machine.vsync;
            if (locked && x<256 && y<240) pixels[y*256+x]=machine.rgb;
        }
    }
    machine.final();
    SDL_StopTextInput();
    SDL_DestroyTexture(texture); SDL_DestroyRenderer(renderer); SDL_DestroyWindow(window);
    SDL_Quit(); return 0;
}
