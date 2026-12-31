// Compare guest-observable data, not host FPS or exact instruction timing.
// No guest memory is injected: every workload uses the committed ROM and SD.
#include "../emulator/machine.hpp"
#include "sd_backing.hpp"
#ifndef MGK1_DIFF_EMULATOR_ONLY
#include "Vtop.h"
#include "Vtop___024root.h"
#include "verilated.h"
#endif
#include <algorithm>
#include <fstream>
#include <iterator>
#include <map>
#include <stdexcept>
#include <string>
#include <vector>

namespace {
using Bytes=std::vector<std::uint8_t>;
using Snapshot=std::map<std::string,Bytes>;
using Path=std::filesystem::path;
void require(bool ok,const std::string& why){if(!ok)throw std::runtime_error(why);}
struct Emu {
    mgk::Machine m;
    explicit Emu(const Path& image){m.load_rom(".");m.mount_sd(".",image);m.reset();}
    void advance(unsigned n){m.run_until(m.cycles+n);}
    void key(unsigned char c){require(m.key(c),"emulator keyboard queue full");}
    unsigned mode()const{return m.mode;}
    unsigned page()const{return m.active_page;}
    bool flip()const{return m.flip_override;}
    unsigned gdc_status()const{return (m.gdc.busy?1:0)|(m.gdc.done?2:0)|(m.gdc.error?4:0);}
    unsigned vram(unsigned a)const{return m.vram.at(a);}
    unsigned reu(unsigned a)const{return m.reu_memory.at(a);}
    std::string console()const{return m.console();}
    void flush(){m.spi.card.flush();}
};
#ifndef MGK1_DIFF_EMULATOR_ONLY
struct Rtl {
    VerilatedContext context;
    Vtop top{&context};
    mgk::RtlSdBacking<decltype(top.rootp->top__DOT__card__DOT__storage)> sd{top.rootp->top__DOT__card__DOT__storage};
    explicit Rtl(const Path& image){
        top.keycode=0;top.reset=1;advance(100);sd.open(image);top.reset=0;
    }
    ~Rtl(){top.final();}
    void tick(){top.clk=0;top.eval();context.timeInc(1);top.clk=1;top.eval();context.timeInc(1);}
    void advance(unsigned n){for(unsigned i=0;i<n;++i)tick();}
    void key(unsigned char c){
        top.keycode=0x80|c;
        for(unsigned i=0;i<100000;++i){
            tick();
            if(top.keystrobe){top.keycode=0;tick();return;}
        }
        throw std::runtime_error("RTL keyboard strobe timeout");
    }
    unsigned mode()const{return top.rootp->top__DOT__native_mode;}
    unsigned page()const{return top.rootp->top__DOT__video__DOT__active_page;}
    bool flip()const{return top.rootp->top__DOT__video__DOT__flip_override;}
    unsigned gdc_status()const{
        const auto* r=top.rootp;
        return (r->top__DOT__video__DOT__gdc__DOT__busy?1:0)|
            (r->top__DOT__video__DOT__gdc__DOT__done?2:0)|
            (r->top__DOT__video__DOT__gdc__DOT__error?4:0);
    }
    unsigned vram(unsigned a)const{return top.rootp->top__DOT__video__DOT__vram__DOT__mem[a];}
    unsigned reu(unsigned a)const{return top.rootp->top__DOT__reu__DOT__mem[a];}
    std::string console()const{
        const auto* r=top.rootp;
        unsigned width=r->top__DOT__video__DOT__map_width;
        if(!width)width=256;
        unsigned base=r->top__DOT__video__DOT__char_base;
        std::string out;
        for(unsigned y=0;y<30;++y){
            std::string row;
            for(unsigned x=0;x<32;++x){
                auto c=vram((base+y*width+x)&0x3ffff);
                row+=c>=32&&c<127?char(c):' ';
            }
            while(!row.empty()&&row.back()==' ')row.pop_back();
            out+=row+'\n';
        }
        return out;
    }
    void flush(){sd.flush();}
};
#endif

template<class E,class F>
void wait(E& e,F condition,const std::string& what,unsigned limit=12000000,unsigned quantum=4096){
    for(unsigned n=0;n<limit;n+=quantum){
        if(condition())return;
        e.advance(quantum);
    }
    require(condition(),"timeout: "+what+"\n"+e.console());
}
template<class E> void screen(E& e,const std::string& expected){
    wait(e,[&]{return e.mode()==1&&e.console().find(expected)!=std::string::npos;},expected);
}
template<class E> void type(E& e,const std::string& command){
    for(unsigned char c:command){e.key(c);e.advance(10000);}
    e.key(13);
}
template<class E> void ok(E& e,const std::string& command){
    type(e,command);screen(e,command+"\n\nOK\n");
    // Allow the prompt handler to reach its input loop before typing again.
    e.advance(10000);
}
template<class E> void boot(E& e){
    screen(e,"MGK BASIC");e.advance(500000);screen(e,"OK\n");
}
template<class E> Bytes frame(E& e,unsigned page){
    Bytes pixels(61440);
    for(unsigned i=0;i<pixels.size();++i)pixels[i]=e.vram(page*65536+i);
    return pixels;
}
template<class E> Bytes list(E& e){
    Bytes bytes;
    unsigned addr=0x800;
    for(unsigned records=0;records<20;++records){
        unsigned op=e.reu(addr);
        if(op==255){bytes.push_back(255);return bytes;}
        unsigned len=9;
        if(op==5||op==4){
            unsigned count=e.reu(addr+1);
            require(count>=3&&count<=16,"invalid polygon vertex count in generated list");
            len+=2*count;
        }else require(op==2,"unexpected camera list opcode "+std::to_string(op));
        for(unsigned i=0;i<len;++i)bytes.push_back(e.reu(addr++));
    }
    throw std::runtime_error("generated camera list has no terminator");
}
template<class E> Snapshot workloads(const Path& image){
    E e(image);boot(e);Snapshot result;
    auto regression=[&](const std::string& name,const std::string& expected){
        ok(e,"LOAD \""+name+"\"");type(e,"RUN");screen(e,expected+"\n");screen(e,"\nOK\n");e.advance(20000);
        result[name]=Bytes(expected.begin(),expected.end());
        std::cout<<name<<": "<<expected<<std::endl;
    };
    ok(e,"CHDIR \"TESTS\"");
    regression("ALL.BAS","PASS 17  FAIL 0");
    regression("REU.BAS","PASS 10  FAIL 0");
    regression("LIST.BAS","LIST PASS 5  FAIL 0");
    ok(e,"CHDIR \"..\"");ok(e,"CHDIR \"GRAPHICS\"");
    regression("MATHHW.BAS","MATH HW PASS 6  FAIL 0");
    regression("DIVHW.BAS","DIV PASS 5  FAIL 0");
    ok(e,"LOAD \"GDCLIST.BAS\"");type(e,"RUN");
    wait(e,[&]{return e.mode()==0&&(e.gdc_status()&1);},"GDCLIST list started",12000000,128);
    wait(e,[&]{return e.mode()==0&&e.gdc_status()==2&&e.vram(0x10000+100*256+128)==200&&e.vram(0x10000+219*256+235)==40;},
         "GDCLIST completed pixels");
    e.advance(200000);
    require(e.gdc_status()==2,"GDCLIST completion status");
    result["GDCLIST status"]={static_cast<std::uint8_t>(e.gdc_status())};
    result["GDCLIST indexed framebuffer"]=frame(e,1);
    for(unsigned i=0;i<25;++i)result["GDCLIST REU input"].push_back(e.reu(i));
    e.key('X');screen(e,"\nOK\n");e.advance(10000);
    std::cout<<"GDCLIST framebuffer captured"<<std::endl;

    type(e,"BRUN \"CAMERA.PRG\"");
    wait(e,[&]{return e.mode()==0;},"CAMERA bitmap mode",12000000,512);
    require(!e.flip(),"first CAMERA frame already presented before pause");
    e.key('0'); // buffered before the initial frame completes: yaw=0 in both engines
    wait(e,[&]{return e.flip()&&e.page()==1;},"CAMERA first page",12000000,128);
    auto first=frame(e,1);
    require(std::count_if(first.begin(),first.end(),[](auto c){return c!=0;})>1000,"empty initial CAMERA frame");
    result["CAMERA page 1"]=first;
    result["CAMERA REU list page 1"]=list(e);
    wait(e,[&]{return e.page()==2;},"CAMERA second page",12000000,128);
    auto second=frame(e,2);
    require(first==second,"CAMERA pause did not hold the initial pose");
    result["CAMERA page 2"]=second;
    result["CAMERA REU list page 2"]=list(e);
    e.key(27);screen(e,"BRUN \"CAMERA.PRG\"\n\nOK\n");
    require(!e.flip(),"CAMERA did not release flip override");
    std::cout<<"CAMERA paused pose, two pages and generated REU lists captured"<<std::endl;
    ok(e,"CHDIR \"..\"");
    ok(e,"MKDIR \"DIFF\"");ok(e,"CHDIR \"DIFF\"");ok(e,"NEW");
    type(e,"10 PRINT \"CROSS ENGINE OK\"");screen(e,"10 PRINT \"CROSS ENGINE OK\"\n");e.advance(20000);
    ok(e,"SAVE \"CHECK.BAS\"");e.flush();
    return result;
}
template<class E> void reopen(const Path& card){
    E e(card);boot(e);ok(e,"CHDIR \"DIFF\"");ok(e,"LOAD \"CHECK.BAS\"");
    type(e,"RUN");screen(e,"RUN\nCROSS ENGINE OK\n");
}
Bytes read_file(const Path& file){
    std::ifstream in(file,std::ios::binary);require(bool(in),"cannot read "+file.string());
    return Bytes(std::istreambuf_iterator<char>(in),{});
}
void compare(const std::string& name,const Bytes& a,const Bytes& b){
    require(a.size()==b.size(),name+": size differs "+std::to_string(a.size())+" vs "+std::to_string(b.size()));
    auto mismatch=std::mismatch(a.begin(),a.end(),b.begin());
    if(mismatch.first!=a.end())
        throw std::runtime_error(name+": first mismatch at offset "+std::to_string(mismatch.first-a.begin())+
            " emulator="+std::to_string(*mismatch.first)+" RTL="+std::to_string(*mismatch.second));
    std::cout<<name<<": MATCH ("<<a.size()<<" bytes)"<<std::endl;
}
}
int main(){
    try{
        auto dir=std::filesystem::temp_directory_path()/("mgk-diff-"+std::to_string(std::chrono::steady_clock::now().time_since_epoch().count()));
        require(std::filesystem::create_directory(dir),"cannot create scratch card directory");
        struct Cleanup{Path path;~Cleanup(){std::error_code ec;std::filesystem::remove_all(path,ec);}} cleanup{dir};
        auto a=dir/"emulator.img";
        // Verify the reset/preload backing bytes before any guest program writes.
        {Emu seed(a);seed.flush();}
#ifndef MGK1_DIFF_EMULATOR_ONLY
        auto b=dir/"rtl.img";
        {Rtl seed(b);seed.flush();}
        compare("initial SD image",read_file(a),read_file(b));
#endif
        std::cout<<"=== Independent C++ emulator ==="<<std::endl;
        auto expected=workloads<Emu>(a);
#ifndef MGK1_DIFF_EMULATOR_ONLY
        std::cout<<"=== Verilator RTL reference ==="<<std::endl;
        auto actual=workloads<Rtl>(b);
        for(const auto& [name,bytes]:expected)compare(name,bytes,actual.at(name));
        compare("persistent SD image",read_file(a),read_file(b));
        reopen<Rtl>(a);reopen<Emu>(b);
        std::cout<<"Cross-engine SD reopen: PASS\nDifferential regression: PASS"<<std::endl;
#else
        reopen<Emu>(a);
        std::cout<<"Emulator-only harness smoke: PASS (no RTL comparison)"<<std::endl;
#endif
        return 0;
    }catch(const std::exception& e){std::cerr<<"Differential regression: FAIL: "<<e.what()<<'\n';return 1;}
}
