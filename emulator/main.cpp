#include "frontend.hpp"
#include <chrono>
#include <cstdlib>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <sstream>
#include <stdexcept>

namespace mgk {
volatile std::sig_atomic_t interrupted=0;
static void stop(int){interrupted=1;}
InputSchedule::InputSchedule(const Options& o):delay(o.key_delay){
    if(!o.command.empty()&&!o.script.empty())throw std::runtime_error("Use only one of --type or --script");
    if(!o.command.empty())events.emplace_back(o.type_at,o.command);
    if(!o.script.empty()){
        std::ifstream in(o.script);
        if(!in)throw std::runtime_error("Cannot open script "+o.script.string());
        std::string line;
        while(std::getline(in,line)){
            auto start=line.find_first_not_of(" \t\r");if(start==std::string::npos||line[start]=='#')continue;
            std::istringstream row(line);u64 at;std::string command;
            if(!(row>>at>>std::ws)||!std::getline(row,command)||(!events.empty()&&at<events.back().first))
                throw std::runtime_error("Invalid or unordered script line: "+line);
            if(!command.empty()&&command.back()=='\r')command.pop_back();
            events.emplace_back(at,command);
        }
    }
}
void InputSchedule::feed(Machine& m){
    while(next_event<events.size()&&events[next_event].first<=m.cycles){
        const auto& command=events[next_event++].second;
        if(command=="@ESC")scripted.push_back(27);
        else{for(unsigned char ch:command)scripted.push_back(ch);scripted.push_back(13);}
    }
    if(!scripted.empty()&&m.cycles>=next_key&&m.key(scripted.front())){
        scripted.pop_front();++delivered;next_key=m.cycles+delay;
    }
}
void trace_cpu(const Machine& m){
    std::cout<<std::hex<<std::setw(4)<<std::setfill('0')<<m.cpu.pc
        <<" A="<<unsigned(m.cpu.a)<<" X="<<unsigned(m.cpu.x)<<" Y="<<unsigned(m.cpu.y)
        <<" S="<<unsigned(m.cpu.s)<<" P="<<unsigned(m.cpu.p)<<" bank="<<unsigned(m.bank)<<std::dec<<'\n';
}
static std::filesystem::path find_root(const char* executable){
    namespace fs=std::filesystem;
    // Allow invocation from the root or directly within build/emulator.
    auto cwd=fs::current_path();
    if(fs::exists(cwd/"rom_init.vh"))return cwd;
    std::error_code ec;auto exe=fs::canonical(executable,ec);
    if(!ec){
        for(auto dir=exe.parent_path();!dir.empty();dir=dir.parent_path()){
            if(fs::exists(dir/"rom_init.vh"))return dir;
            if(dir==dir.parent_path())break;
        }
    }
    return cwd;
}
static void help(){
    std::cout<<"MGK-1 native emulator (windowed by default; headless build is separate)\n"
        <<"  mgk1-emu [--headless|--benchmark] [--cycles N] [--uncapped]\n"
        <<"           [--rom-root DIR] [--sd-image FILE|--volatile-sd]\n"
        <<"           [--type BASIC|--script FILE] [--type-at N] [--key-delay N]\n"
        <<"           [--ppm FILE] [--trace]\n";
}
}
int main(int argc,char** argv){
    using namespace mgk;
    try{
        Options o;
#ifdef MGK_HEADLESS_ONLY
        o.headless=true;
#endif
        for(int i=1;i<argc;++i){
            std::string arg=argv[i];
            auto value=[&](){if(++i>=argc)throw std::runtime_error("Missing value for "+arg);return std::string(argv[i]);};
            if(arg=="--cycles")o.limit=std::stoull(value());
            else if(arg=="--rom-root")o.root=value();
            else if(arg=="--sd-image")o.sd_image=value();
            else if(arg=="--volatile-sd")o.volatile_sd=true;
            else if(arg=="--type")o.command=value();
            else if(arg=="--script")o.script=value();
            else if(arg=="--key-delay")o.key_delay=std::stoull(value());
            else if(arg=="--type-at")o.type_at=std::stoull(value());
            else if(arg=="--ppm")o.ppm=value();
            else if(arg=="--trace")o.trace=true;
            else if(arg=="--headless"||arg=="--benchmark")o.headless=true;
            else if(arg=="--uncapped")o.uncapped=true;
            else if(arg=="--help"){help();return 0;}
            else throw std::runtime_error("Unknown option "+arg);
        }
        if(o.volatile_sd&&!o.sd_image.empty())throw std::runtime_error("Use only one of --volatile-sd or --sd-image");
        if(o.root.empty())o.root=find_root(argv[0]);
        if(o.headless&&!o.limit)o.limit=8000000;
        if(!o.headless&&!o.limit&&o.script.empty()&&o.command.empty()&&!o.volatile_sd&&o.sd_image.empty())o.sd_image=o.root/default_sd_image;
        InputSchedule schedule(o);
        Machine m;m.load_rom(o.root);m.mount_sd(o.root,o.sd_image);m.reset();
        std::signal(SIGINT,stop);std::signal(SIGTERM,stop);
        std::cout<<"SD card: "<<(o.sd_image.empty()?"volatile (RTL preload)":o.sd_image.string())<<'\n'<<std::flush;
        auto start=std::chrono::steady_clock::now();
        try{
            if(o.headless){
                while(m.cycles<o.limit&&!m.cpu.stopped&&!interrupted){
                    if(!schedule.complete())schedule.feed(m);
                    if(o.trace)trace_cpu(m);
                    m.step();
                }
            }
#ifndef MGK_HEADLESS_ONLY
            else run_interactive(m,o,schedule);
#endif
        }catch(...){m.spi.card.flush();throw;}
        double seconds=std::chrono::duration<double>(std::chrono::steady_clock::now()-start).count();
        m.spi.card.flush();
        std::cout<<"Master cycles: "<<m.cycles<<"\nSeconds: "<<seconds<<"\nMaster cycles/s: "<<(seconds>0?m.cycles/seconds:0)
                 <<"\nInstruction steps: "<<m.instructions<<"\nVblank frames: "<<m.frames
                 <<"\nSD sectors read: "<<m.spi.card.sectors_read()<<"\nSD sectors written: "<<m.spi.card.sectors_written()
                 <<"\nPC: $"<<std::hex<<m.cpu.pc<<" bank: "<<unsigned(m.bank)<<" mode: "<<unsigned(m.mode)<<std::dec
                 <<"\nScript events: "<<schedule.next_event<<'/'<<schedule.events.size()
                 <<"\nTyped bytes: "<<schedule.delivered<<"\n--- console tile map ---\n"<<m.console();
        for(unsigned i=0;i<256;++i)if(m.unsupported_reads[i]||m.unsupported_writes[i])
            std::cout<<"Unimplemented/reserved MMIO $"<<std::hex<<(0xbf00+i)<<std::dec
                     <<": reads="<<m.unsupported_reads[i]<<" writes="<<m.unsupported_writes[i]<<'\n';
        if(!o.ppm.empty()){
            std::ofstream out(o.ppm,std::ios::binary);out<<"P6\n256 240\n255\n";
            for(auto v:m.render()){char rgb[]={char(v),char(v>>8),char(v>>16)};out.write(rgb,3);}
            if(!out)throw std::runtime_error("Cannot write "+o.ppm.string());
        }
        return (m.cpu.stopped||(!schedule.complete()&&!interrupted))?1:0;
    }catch(const std::exception& e){std::cerr<<"mgk1-emu: "<<e.what()<<'\n';return 2;}
}
