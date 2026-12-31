#define SDL_MAIN_HANDLED
#include <SDL.h>
#include "frontend.hpp"
#include "status.hpp"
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
        SDL_WINDOWPOS_CENTERED,768,3*(Machine::height+status_height),SDL_WINDOW_SHOWN|SDL_WINDOW_RESIZABLE);
    if(!window)throw display_error("SDL window creation failed");
    struct Window {SDL_Window* p;~Window(){SDL_DestroyWindow(p);}} w{window};
    // 256x240 is inexpensive to draw on the CPU, and this avoids libEGL/DRI
    // GPU permission and GL context failures with X11 forwarding.
    auto* renderer=SDL_CreateRenderer(window,-1,SDL_RENDERER_SOFTWARE);
    if(!renderer)throw display_error("SDL software renderer creation failed");
    struct Renderer {SDL_Renderer* p;~Renderer(){SDL_DestroyRenderer(p);}} r{renderer};
    if(SDL_RenderSetLogicalSize(renderer,Machine::width,Machine::height+status_height)!=0)throw display_error("SDL logical size setup failed");
    auto* texture=SDL_CreateTexture(renderer,SDL_PIXELFORMAT_ABGR8888,SDL_TEXTUREACCESS_STREAMING,256,240);
    if(!texture)throw display_error("SDL texture creation failed");
    struct Texture {SDL_Texture* p;~Texture(){SDL_DestroyTexture(p);}} t{texture};
    if(SDL_SetTextureBlendMode(texture,SDL_BLENDMODE_NONE)!=0)throw display_error("SDL blend mode setup failed");
    auto* status_texture=SDL_CreateTexture(renderer,SDL_PIXELFORMAT_ABGR8888,
        SDL_TEXTUREACCESS_STREAMING,status_width,status_height);
    if(!status_texture)throw display_error("SDL status texture creation failed");
    Texture status_owner{status_texture};
    if(SDL_SetTextureBlendMode(status_texture,SDL_BLENDMODE_NONE)!=0)
        throw display_error("SDL status blend mode setup failed");
    const SDL_Rect guest_rect{0,0,int(Machine::width),int(Machine::height)};
    const SDL_Rect status_rect{0,int(Machine::height),int(status_width),int(status_height)};
    std::string status=status_initial(m.speed);
    auto update_status_texture=[&](){
        auto pixels=status_pixels(status);
        if(SDL_UpdateTexture(status_texture,nullptr,pixels.data(),status_width*sizeof(u32))!=0)
            throw display_error("SDL status texture update failed");
    };
    update_status_texture();
    SDL_ShowWindow(window);SDL_RaiseWindow(window);
    std::cout<<"SDL window opened: driver="<<SDL_GetCurrentVideoDriver()
             <<" DISPLAY="<<env("DISPLAY")<<" renderer=software"<<'\n'<<std::flush;
    SDL_StartTextInput();
    struct TextInput {~TextInput(){SDL_StopTextInput();}} input;
    std::deque<u8> keys;
    using clock=std::chrono::steady_clock;
    auto epoch=clock::now();
    u64 epoch_cycles=m.cycles,displayed=m.frames,presented=0;
    u64 guest_presented=0,sampled_presented=0,sampled_cycles=m.cycles,status_refreshes=0;
    auto sampled_at=epoch;
    unsigned sampled_speed=m.speed;
    u64 last_writes=0,flushed_writes=0;auto last_write=epoch;
    bool running=true;
    auto present=[&](){
        auto pixels=m.render();
        if(SDL_UpdateTexture(texture,nullptr,pixels.data(),256*sizeof(u32))!=0||
           SDL_RenderClear(renderer)!=0||SDL_RenderCopy(renderer,texture,nullptr,&guest_rect)!=0||
           SDL_RenderCopy(renderer,status_texture,nullptr,&status_rect)!=0)
            throw display_error("SDL frame presentation failed");
        SDL_RenderPresent(renderer);
        if(displayed!=m.frames)++guest_presented;
        displayed=m.frames;++presented;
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
        // A separate wall-clock sample is independent of the pacing epoch,
        // and does not count expose/status-only redraws as guest FPS.
        auto sample_now=clock::now();
        double sample_seconds=std::chrono::duration<double>(sample_now-sampled_at).count();
        bool status_changed=false;
        if(m.speed!=sampled_speed){
            // Reset the measurement when the selected MHz changes; don't
            // assign the previous speed's partial sample to the new setting.
            sampled_speed=m.speed;sampled_at=sample_now;
            sampled_cycles=m.cycles;sampled_presented=guest_presented;
            status=status_initial(sampled_speed);
            status_changed=true;
        }else if(sample_seconds>=0.5){
            auto rate=status_rate(m.cycles-sampled_cycles,guest_presented-sampled_presented,
                                  sample_seconds,Machine::master_hz,sampled_speed);
            status=status_text(sampled_speed,rate);
            sampled_at=sample_now;sampled_cycles=m.cycles;sampled_presented=guest_presented;
            ++status_refreshes;status_changed=true;
        }
        if(status_changed)update_status_texture();
        if(displayed!=m.frames||redraw||status_changed)present();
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
    std::cout<<"SDL presented frames: "<<presented<<'\n'
             <<"SDL status updates: "<<status_refreshes<<'\n'
             <<"SDL status: "<<status<<'\n';
}
}
