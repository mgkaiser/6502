#define SDL_MAIN_HANDLED
#include <SDL.h>
#include "machine.hpp"
#include <algorithm>
#include <chrono>
#include <deque>
#include <iostream>
#include <stdexcept>
#include <thread>

int main(int argc,char** argv){
    try{
        bool uncapped=false;mgk::u64 limit=0;
        std::filesystem::path root=".";
        for(int i=1;i<argc;++i){
            std::string arg=argv[i];
            if(arg=="--uncapped")uncapped=true;
            else if(arg=="--cycles"&&i+1<argc)limit=std::stoull(argv[++i]);
            else if(arg=="--rom-root"&&i+1<argc)root=argv[++i];
            else if(arg=="--help"){std::cout<<"mgk1-emu-sdl [--rom-root DIR] [--uncapped] [--cycles N]\n";return 0;}
            else throw std::runtime_error("Unknown or incomplete argument "+arg);
        }
        mgk::Machine m;m.load_rom(root);m.reset();
        SDL_SetMainReady();
        if(SDL_Init(SDL_INIT_VIDEO|SDL_INIT_EVENTS)!=0)throw std::runtime_error(SDL_GetError());
        struct Quit {~Quit(){SDL_Quit();}} quit;
        SDL_SetHint(SDL_HINT_RENDER_SCALE_QUALITY,"0");
        auto* window=SDL_CreateWindow("MGK-1 native emulator",SDL_WINDOWPOS_CENTERED,SDL_WINDOWPOS_CENTERED,768,720,SDL_WINDOW_RESIZABLE);
        if(!window)throw std::runtime_error(SDL_GetError());
        struct Window {SDL_Window* p;~Window(){SDL_DestroyWindow(p);}} w{window};
        auto* renderer=SDL_CreateRenderer(window,-1,0);
        if(!renderer)renderer=SDL_CreateRenderer(window,-1,SDL_RENDERER_SOFTWARE);
        if(!renderer)throw std::runtime_error(SDL_GetError());
        struct Renderer {SDL_Renderer* p;~Renderer(){SDL_DestroyRenderer(p);}} r{renderer};
        if(SDL_RenderSetLogicalSize(renderer,256,240)!=0)throw std::runtime_error(SDL_GetError());
        auto* texture=SDL_CreateTexture(renderer,SDL_PIXELFORMAT_ABGR8888,SDL_TEXTUREACCESS_STREAMING,256,240);
        if(!texture)throw std::runtime_error(SDL_GetError());
        struct Texture {SDL_Texture* p;~Texture(){SDL_DestroyTexture(p);}} t{texture};
        SDL_StartTextInput();
        struct TextInput {~TextInput(){SDL_StopTextInput();}} input;
        std::deque<mgk::u8> keys;
        using clock=std::chrono::steady_clock;
        auto start=clock::now(),epoch=start;
        mgk::u64 epoch_cycles=0,displayed=0;
        bool running=true;
        while(running&&!m.cpu.stopped&&(!limit||m.cycles<limit)){
            SDL_Event event;
            while(SDL_PollEvent(&event)){
                if(event.type==SDL_QUIT)running=false;
                if(event.type==SDL_TEXTINPUT){
                    for(const unsigned char* p=reinterpret_cast<const unsigned char*>(event.text.text);*p;++p)
                        if(*p>=32&&*p<127&&keys.size()<4096)keys.push_back(*p);
                }
                if(event.type==SDL_KEYDOWN){
                    int code=0;
                    switch(event.key.keysym.sym){
                    case SDLK_RETURN:case SDLK_KP_ENTER:code=13;break;
                    case SDLK_BACKSPACE:code=8;break;case SDLK_ESCAPE:code=27;break;
                    case SDLK_UP:code=0x0b;break;case SDLK_DOWN:code=0x0a;break;
                    case SDLK_LEFT:code=0x1d;break;case SDLK_RIGHT:code=0x1e;break;
                    case SDLK_c:if(event.key.keysym.mod&KMOD_CTRL)code=3;break;
                    case SDLK_BACKSLASH:if(event.key.keysym.mod&KMOD_CTRL)code=0x1c;break;
                    default:break;
                    }
                    if(code&&keys.size()<4096)keys.push_back(code);
                }
            }
            if(!running)break;
            auto now=clock::now();
            auto elapsed=std::chrono::duration<double>(now-epoch).count();
            auto target=uncapped?m.cycles+80000:epoch_cycles+mgk::u64(elapsed*mgk::Machine::master_hz);
            // Do not run seconds of backlog after the host window is suspended.
            if(!uncapped&&target>m.cycles+800000){epoch=now;epoch_cycles=m.cycles;target=m.cycles+80000;}
            target=std::min(target,m.cycles+80000);
            if(limit)target=std::min(target,limit);
            while(m.cycles<target&&!m.cpu.stopped){
                if(!keys.empty()&&m.key(keys.front()))keys.pop_front();
                m.step();
            }
            if(displayed!=m.frames){
                auto pixels=m.render();
                if(SDL_UpdateTexture(texture,nullptr,pixels.data(),256*sizeof(mgk::u32))!=0||
                   SDL_RenderClear(renderer)!=0||SDL_RenderCopy(renderer,texture,nullptr,nullptr)!=0)
                    throw std::runtime_error(SDL_GetError());
                SDL_RenderPresent(renderer);displayed=m.frames;
            }
            if(!uncapped)std::this_thread::sleep_for(std::chrono::milliseconds(1));
        }
        double seconds=std::chrono::duration<double>(clock::now()-start).count();
        std::cout<<"Master cycles: "<<m.cycles<<"\nSeconds: "<<seconds<<"\nMaster cycles/s: "<<m.cycles/seconds
                 <<"\nVblank frames: "<<m.frames<<'\n';
        return 0;
    }catch(const std::exception& e){std::cerr<<e.what()<<'\n';return 1;}
}
