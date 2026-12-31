#include "machine.hpp"
#include <chrono>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <sstream>
#include <stdexcept>

int main(int argc,char** argv){
    try{
        mgk::u64 limit=8000000,delay=10000,type_at=1000000;
        std::filesystem::path root=".";
        std::string command,ppm;
        bool trace=false;
        for(int i=1;i<argc;++i){
            std::string arg=argv[i];
            auto value=[&](){if(++i>=argc)throw std::runtime_error("Missing value for "+arg);return std::string(argv[i]);};
            if(arg=="--cycles")limit=std::stoull(value());
            else if(arg=="--rom-root")root=value();
            else if(arg=="--type")command=value();
            else if(arg=="--key-delay")delay=std::stoull(value());
            else if(arg=="--type-at")type_at=std::stoull(value());
            else if(arg=="--ppm")ppm=value();
            else if(arg=="--trace")trace=true;
            else if(arg=="--headless"||arg=="--benchmark"){}
            else if(arg=="--help"){std::cout<<"mgk1-emu [--rom-root DIR] [--cycles N] [--type BASIC] [--type-at N] [--key-delay N] [--ppm FILE] [--trace]\n";return 0;}
            else throw std::runtime_error("Unknown option "+arg);
        }
        mgk::Machine m;m.load_rom(root);m.reset();
        auto start=std::chrono::steady_clock::now();
        std::size_t next=0;mgk::u64 next_key=type_at;
        if(!command.empty())command+='\r';
        while(m.cycles<limit&&!m.cpu.stopped){
            if(next<command.size()&&m.cycles>=next_key&&m.key(command[next])){
                ++next;next_key=m.cycles+delay;
            }
            if(trace)std::cout<<std::hex<<std::setw(4)<<std::setfill('0')<<m.cpu.pc
                <<" A="<<unsigned(m.cpu.a)<<" X="<<unsigned(m.cpu.x)<<" Y="<<unsigned(m.cpu.y)
                <<" S="<<unsigned(m.cpu.s)<<" P="<<unsigned(m.cpu.p)<<" bank="<<unsigned(m.bank)<<std::dec<<'\n';
            m.step();
        }
        double seconds=std::chrono::duration<double>(std::chrono::steady_clock::now()-start).count();
        std::cout<<"Master cycles: "<<m.cycles<<"\nSeconds: "<<seconds<<"\nMaster cycles/s: "<<m.cycles/seconds
                 <<"\nInstruction steps: "<<m.instructions<<"\nVblank frames: "<<m.frames
                 <<"\nPC: $"<<std::hex<<m.cpu.pc<<" bank: "<<unsigned(m.bank)<<" mode: "<<unsigned(m.mode)<<std::dec
                 <<"\nTyped bytes: "<<next<<'/'<<command.size()<<"\n--- console tile map ---\n"<<m.console();
        for(unsigned i=0;i<256;++i)if(m.unsupported_reads[i]||m.unsupported_writes[i])
            std::cout<<"Unimplemented/reserved MMIO $"<<std::hex<<(0xbf00+i)<<std::dec
                     <<": reads="<<m.unsupported_reads[i]<<" writes="<<m.unsupported_writes[i]<<'\n';
        if(!ppm.empty()){
            std::ofstream out(ppm,std::ios::binary);out<<"P6\n256 240\n255\n";
            for(auto v:m.render()){char rgb[]={char(v),char(v>>8),char(v>>16)};out.write(rgb,3);}
            if(!out)throw std::runtime_error("Cannot write "+ppm);
        }
        return m.cpu.stopped||next!=command.size()?1:0;
    }catch(const std::exception& e){std::cerr<<e.what()<<'\n';return 2;}
}
