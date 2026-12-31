#define SDL_MAIN_HANDLED
#include <SDL.h>
#include "frontend.hpp"
#include <algorithm>
#include <chrono>
#include <cstdlib>
#include <deque>
#include <iostream>
#include <stdexcept>
#include <thread>

namespace mgk {
static const char* env(const char* name){
    auto* value=std::getenv(name);return value?value:"";
}
void run_interactive(Machine& m,const Options& options,InputSchedule& schedule){
    const bool explicit_driver=*env("SDL_VIDEODRIVER");
    SDL_SetMainReady();
    SDL_SetHint(SDL_HINT_NO_SIGNAL_HANDLERS,"1");
#if defined(__linux__)
    // XQuartz over SSH: don't allow SDL to silently choose an invisible
    // offscreen backend if no usable display is forwarded.
    if(!*env("SDL_VIDEODRIVER")){
        if(*env("DISPLAY")&&!*env("WAYLAND_DISPLAY"))SDL_setenv("SDL_VIDEODRIVER","x11",1);
        else if(!*env("DISPLAY")&&!*env("WAYLAND_DISPLAY"))
            throw std::runtime_error("No graphical display (DISPLAY/WAYLAND_DISPLAY unset). Reconnect with SSH -Y and XQuartz running, or use --headless.");
    }
#endif
    auto display_error=[](const std::string& what){
        return std::runtime_error(what+": "+SDL_GetError()+
            " [DISPLAY="+env("DISPLAY")+", WAYLAND_DISPLAY="+env("WAYLAND_DISPLAY")+
            ", SDL_VIDEODRIVER="+env("SDL_VIDEODRIVER")+"]");
    };
    if(SDL_Init(SDL_INIT_VIDEO|SDL_INIT_EVENTS)!=0)throw display_error("SDL initialization failed");
    struct Quit {~Quit(){SDL_Quit();}} quit;
    auto driver=std::string(SDL_GetCurrentVideoDriver()?SDL_GetCurrentVideoDriver():"unknown");
    if(!explicit_driver&&(driver=="dummy"||driver=="offscreen"))
        throw std::runtime_error("SDL selected an invisible video backend ("+driver+"). Check DISPLAY and XQuartz forwarding, or use --headless.");
    SDL_SetHint(SDL_HINT_RENDER_SCALE_QUALITY,"0");
    auto* window=SDL_CreateWindow("MGK-1 native emulator",SDL_WINDOWPOS_CENTERED,
        SDL_WINDOWPOS_CENTERED,768,720,SDL_WINDOW_SHOWN|SDL_WINDOW_RESIZABLE);
    if(!window)throw display_error("SDL window creation failed");
    struct Window {SDL_Window* p;~Window(){SDL_DestroyWindow(p);}} w{window};
    // 256x240 is inexpensive to draw on the CPU, and this avoids libEGL/DRI
    // GPU permission and GL context failures with X11 forwarding.
    auto* renderer=SDL_CreateRenderer(window,-1,SDL_RENDERER_SOFTWARE);
    if(!renderer)throw display_error("SDL software renderer creation failed");
    struct Renderer {SDL_Renderer* p;~Renderer(){SDL_DestroyRenderer(p);}} r{renderer};
    if(SDL_RenderSetLogicalSize(renderer,256,240)!=0)throw display_error("SDL logical size setup failed");
    auto* texture=SDL_CreateTexture(renderer,SDL_PIXELFORMAT_ABGR8888,SDL_TEXTUREACCESS_STREAMING,256,240);
    if(!texture)throw display_error("SDL texture creation failed");
    struct Texture {SDL_Texture* p;~Texture(){SDL_DestroyTexture(p);}} t{texture};
    if(SDL_SetTextureBlendMode(texture,SDL_BLENDMODE_NONE)!=0)throw display_error("SDL blend mode setup failed");
    SDL_ShowWindow(window);SDL_RaiseWindow(window);
    std::cout<<"SDL window opened: driver="<<SDL_GetCurrentVideoDriver()
             <<" DISPLAY="<<env("DISPLAY")<<" renderer=software"<<'\n'<<std::flush;
    SDL_StartTextInput();
    struct TextInput {~TextInput(){SDL_StopTextInput();}} input;
    std::deque<u8> keys;
    using clock=std::chrono::steady_clock;
    auto epoch=clock::now();
    u64 epoch_cycles=0,displayed=0,presented=0;
    u64 last_writes=0,flushed_writes=0;auto last_write=epoch;
    bool running=true;
    auto present=[&](){
        auto pixels=m.render();
        if(SDL_UpdateTexture(texture,nullptr,pixels.data(),256*sizeof(u32))!=0||
           SDL_RenderClear(renderer)!=0||SDL_RenderCopy(renderer,texture,nullptr,nullptr)!=0)
            throw display_error("SDL frame presentation failed");
        SDL_RenderPresent(renderer);displayed=m.frames;++presented;
    };
    present();
    while(running&&!m.cpu.stopped&&!interrupted&&(!options.limit||m.cycles<options.limit)){
        SDL_Event event;bool redraw=false;
        while(SDL_PollEvent(&event)){
            if(event.type==SDL_QUIT)running=false;
            if(event.type==SDL_WINDOWEVENT&&event.window.event==SDL_WINDOWEVENT_EXPOSED)redraw=true;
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
        auto now=clock::now();auto elapsed=std::chrono::duration<double>(now-epoch).count();
        auto target=options.uncapped?m.cycles+80000:epoch_cycles+u64(elapsed*Machine::master_hz);
        // Do not run seconds of backlog after the host window is suspended.
        if(!options.uncapped&&target>m.cycles+800000){epoch=now;epoch_cycles=m.cycles;target=m.cycles+80000;}
        target=std::min(target,m.cycles+80000);
        if(options.limit)target=std::min(target,options.limit);
        while(m.cycles<target&&!m.cpu.stopped&&!interrupted){
            if(!keys.empty()&&m.key(keys.front()))keys.pop_front();
            if(!schedule.complete())schedule.feed(m);
            if(options.trace)trace_cpu(m);
            m.step();
        }
        if(displayed!=m.frames||redraw)present();
        // Checkpoint persistent media once writes have been quiet for half a
        // second, in addition to the final flush. A dropped X11 connection
        // should not lose an entire interactive session's completed saves.
        if(!options.sd_image.empty()){
            auto writes=m.spi.card.sectors_written();
            if(writes!=last_writes){last_writes=writes;last_write=clock::now();}
            else if(writes!=flushed_writes&&clock::now()-last_write>=std::chrono::milliseconds(500)){
                m.spi.card.flush();flushed_writes=writes;
            }
        }
        if(!options.uncapped)std::this_thread::sleep_for(std::chrono::milliseconds(1));
    }
    std::cout<<"SDL presented frames: "<<presented<<'\n';
}
}
