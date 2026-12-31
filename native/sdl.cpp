#define SDL_MAIN_HANDLED
#include <SDL.h>
#include "Vtop.h"
#include "Vtop___024root.h"
#include "verilated.h"
#include "sd_backing.hpp"
#include <array>
#include <deque>
#include <cstdint>
#include <iostream>
#include <chrono>
#include <string>
#include <fstream>
#include <sstream>
#include <vector>
#include <utility>

int main(int argc, char** argv) {
    std::uint64_t limit=0,key_delay=100000;
    std::filesystem::path sd_image;
    bool volatile_sd=false,allow_text=false;
    std::vector<std::pair<std::uint64_t,std::string>> schedule;
    for(int i=1;i<argc;++i) {
        std::string arg=argv[i];
        if(arg=="--cycles" && i+1<argc) limit=std::stoull(argv[++i]);
        else if(arg=="--sd-image"&&i+1<argc)sd_image=argv[++i];
        else if(arg=="--volatile-sd")volatile_sd=true;
        else if(arg=="--allow-text")allow_text=true;
        else if(arg=="--key-delay"&&i+1<argc)key_delay=std::stoull(argv[++i]);
        else if(arg=="--help"){
            std::cout<<"mgk1-sdl [--cycles N] [--script FILE] [--key-delay N] [--allow-text] [--sd-image FILE|--volatile-sd]\n";return 0;
        }
        else if(arg=="--script" && i+1<argc) {
            std::ifstream in(argv[++i]);
            if(!in) { std::cerr<<"Cannot open input script\n"; return 2; }
            std::string line;
            while(std::getline(in,line)) {
                if(line.empty() || line[0]=='#') continue;
                std::istringstream row(line);
                std::uint64_t at; std::string command;
                if(!(row>>at>>std::ws) || !std::getline(row,command) ||
                   (!schedule.empty() && at<schedule.back().first)) return 2;
                schedule.emplace_back(at,command);
            }
        }else if(arg.rfind("--",0)==0){std::cerr<<"Unknown or incomplete option: "<<arg<<'\n';return 2;}
    }
    if(volatile_sd&&!sd_image.empty()){std::cerr<<"Use only one of --sd-image or --volatile-sd\n";return 2;}
    if(!volatile_sd&&!limit&&schedule.empty()&&sd_image.empty())sd_image=mgk::default_sd_image;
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
    mgk::RtlSdBacking sd(machine.rootp->top__DOT__card__DOT__storage);
    try{sd.open(sd_image);}catch(const std::exception& e){
        std::cerr<<e.what()<<'\n';machine.final();SDL_StopTextInput();
        SDL_DestroyTexture(texture);SDL_DestroyRenderer(renderer);SDL_DestroyWindow(window);SDL_Quit();return 2;
    }
    machine.reset = 0;
    std::array<std::uint32_t, 256*240> pixels{};
    std::deque<unsigned char> keys;
    bool running = true, active = false, release = false;
    bool sd_error=false;
    SDL_SetTextureBlendMode(texture, SDL_BLENDMODE_NONE);
    int previous_y = -1;
    unsigned frame_count = 0;
    unsigned indexed = 0;
    int last_mode = -1;
    std::uint64_t completed=0, presented=0, changed=0, previous_hash=0;
    std::size_t next_event=0;
    std::uint64_t next_key_cycle=0, bitmap_frames=0;
    const auto start=std::chrono::steady_clock::now();
    while (running && !context.gotFinish() && (!limit || completed<limit)) {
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
        for (int i=0; running && i<4096 && !context.gotFinish() && (!limit || completed<limit); ++i) {
            while(next_event<schedule.size() && schedule[next_event].first<=completed) {
                const auto& command=schedule[next_event++].second;
                if(command=="@ESC") keys.push_back(27);
                else { for(unsigned char ch:command) keys.push_back(ch); keys.push_back(13); }
            }
            if (release) { machine.keycode=0; release=false; }
            else if (!active && !keys.empty() && (schedule.empty() || completed>=next_key_cycle)) { machine.keycode=0x80 | keys.front(); active=true; }
            tick(); ++completed;
            if (active && machine.keystrobe) {
                keys.pop_front(); active=false; release=true;
                next_key_cycle=completed+key_delay;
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
                ++presented;
#ifndef MGK1_NO_DIAGNOSTICS
                if(machine.rootp->top__DOT__native_mode==0) ++bitmap_frames;
#endif
                if(limit) {
                    std::uint64_t hash=14695981039346656037ULL;
                    for(auto pixel:pixels) { hash^=pixel; hash*=1099511628211ULL; }
                    if(presented==1 || hash!=previous_hash) ++changed;
                    previous_hash=hash;
                }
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
        try{sd.checkpoint();}catch(const std::exception& e){std::cerr<<e.what()<<'\n';sd_error=true;running=false;}
    }
    const double seconds=std::chrono::duration<double>(std::chrono::steady_clock::now()-start).count();
    try{sd.flush();}catch(const std::exception& e){std::cerr<<e.what()<<'\n';sd_error=true;}
    machine.final();
    std::cout<<"Master cycles: "<<completed<<"\nSeconds: "<<seconds
             <<"\nMaster cycles/s: "<<completed/seconds<<"\nPresented frames: "<<presented
             <<"\nRaster FPS: "<<presented/seconds<<"\nChanged frames: "<<changed
             <<"\nBitmap frames: "<<bitmap_frames<<"\nFinal frame hash: "<<previous_hash<<"\nScript events: "<<next_event<<"/"<<schedule.size()<<"\n";
    SDL_StopTextInput();
    SDL_DestroyTexture(texture); SDL_DestroyRenderer(renderer); SDL_DestroyWindow(window);
    SDL_Quit(); return (sd_error || (limit && (completed!=limit || next_event!=schedule.size() || !keys.empty() || (!allow_text && !schedule.empty() && bitmap_frames==0)))) ? 1 : 0;
}

