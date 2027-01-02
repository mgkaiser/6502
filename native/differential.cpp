// Compare guest-observable data, not host FPS or exact instruction timing.
// No guest memory is injected: every workload uses the committed ROM and SD.
#include "../emulator/machine.hpp"
#include "sd_backing.hpp"
#if defined(MGK1_DIFF_FPGA)
#include "Vmgk_fpga_fixture.h"
#include "Vmgk_fpga_fixture___024root.h"
#include "verilated.h"
#elif !defined(MGK1_DIFF_EMULATOR_ONLY)
#include "Vtop.h"
#include "Vtop___024root.h"
#include "verilated.h"
#endif
#include <algorithm>
#include <array>
#include <cstdint>
#include <iostream>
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
using Screen=std::array<std::uint32_t,256*240>;
void require(bool ok,const std::string& why){if(!ok)throw std::runtime_error(why);}
// Capture actual output at raster coordinates, not a reconstruction from
// VRAM. Static scenes are allowed to settle before requesting a frame.
// Each coordinate is sampled once even when PIXEL_DIV > 1.
template<class E> Screen capture_raster(E& e,unsigned clocks_per_pixel){
    Screen pixels{};
    unsigned previous=~0u, count=0;
    bool started=false;
    for(unsigned i=0;i<3*309*262*clocks_per_pixel;++i){
        e.tick();
        const unsigned x=e.x(),y=e.y(),pos=y*309+x;
        if(pos==previous)continue;
        previous=pos;
        if(!started){
            if(x!=0||y!=0)continue;
            started=true;
        }
        if(x<256&&y<240){
            require(y*256+x==count,"raster skipped/reordered visible pixel");
            pixels[count++]=e.rgb();
            if(count==pixels.size())return pixels;
        }
    }
    throw std::runtime_error("raster frame capture timed out");
}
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
    Screen display(){return m.render();}
    bool reu_busy()const{return m.reu.busy;}
    unsigned reu_op()const{return m.reu.op;}
    unsigned reu_source()const{return m.reu.offset_cfg;}
    unsigned reu_video()const{return (unsigned(m.reu.video_hi)<<16)|m.reu.host_cfg;}
    unsigned reu_length()const{return m.reu.len_cfg;}
    unsigned reu_status()const{return (m.reu.busy?1:0)|(m.reu.done?2:0)|(m.reu.error?4:0);}
    void check_spi()const{require(m.spi.card.sectors_read()>0,"emulator SD read traffic missing");}
    void flush(){m.spi.card.flush();}
};
#if defined(MGK1_DIFF_FPGA)
// Test-only wrapper. The board pins are connected to the existing RTL SDHC
// device; the only host write is mounting its backing image while reset.
struct Rtl {
    VerilatedContext context;
    Vmgk_fpga_fixture top{&context};
    mgk::RtlSdBacking<decltype(top.rootp->mgk_fpga_fixture__DOT__card__DOT__storage)>
        sd{top.rootp->mgk_fpga_fixture__DOT__card__DOT__storage};
    std::uint64_t phase=0,selected_rises=0;
    bool previous_sclk=false;
    static constexpr std::uint64_t system_hz=19429920,virtual_hz=8000000;
    explicit Rtl(const Path& image){
        top.clk=0;top.fast_clk=0;top.reset=1;top.restore_n=1;top.keycode=0;
        top.probe_addr=0;top.eval();
        advance(100);sd.open(image);top.reset=0;
    }
    ~Rtl(){top.final();}
    void tick(){
        // Same phase relationship as fpga_top_tb: 4 fast cycles per
        // system cycle, fast falling edge coincident with system edges.
        // Every edge is evaluated; no accelerated peripheral bypass.
        for(unsigned edge=0;edge<8;++edge){
            context.timeInc(5);
            top.fast_clk=(edge&1)==0;
            if(edge==3)top.clk=1;
            if(edge==7)top.clk=0;
            top.eval();
        }
        if(!top.sd_cs_n && top.sd_sclk && !previous_sclk)++selected_rises;
        previous_sclk=top.sd_sclk;
    }
    void advance(unsigned n){
        // Shared timeouts and keyboard cadence are in virtual 8 MHz
        // reference cycles, not FPGA system-clock edges or raster frames.
        phase+=std::uint64_t(n)*system_hz;
        auto ticks=phase/virtual_hz;phase%=virtual_hz;
        while(ticks--)tick();
    }
    void key(unsigned char c){
        top.keycode=0x80|c;
        for(unsigned i=0;i<250000;++i){
            tick();
            if(top.keystrobe){top.keycode=0;tick();return;}
        }
        throw std::runtime_error("FPGA keyboard strobe timeout");
    }
    unsigned mode()const{return top.mode;}
    unsigned page()const{return top.page;}
    bool flip()const{return top.flip;}
    unsigned gdc_status()const{return top.gdc_status;}
    unsigned vram(unsigned a){top.probe_addr=a;top.eval();return top.probe_vram;}
    unsigned reu(unsigned a){top.probe_addr=a;top.eval();return top.probe_reu;}
    unsigned x()const{return top.raster_x;}
    unsigned y()const{return top.raster_y;}
    std::uint32_t rgb()const{return top.rgb;}
    Screen display(){return capture_raster(*this,4);}
    bool reu_busy()const{return top.reu_status&1;}
    unsigned reu_op()const{return top.reu_op;}
    unsigned reu_source()const{return top.reu_source;}
    unsigned reu_video()const{return top.reu_video;}
    unsigned reu_length()const{return top.reu_length;}
    unsigned reu_status()const{return top.reu_status;}
    std::string console(){
        unsigned width=top.map_width?top.map_width:256,base=top.char_base;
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
    void check_spi()const{
        require(selected_rises>0,"FPGA SD pins carried no selected clock edges");
        std::cout<<"FPGA selected SPI rising edges: "<<selected_rises<<" (physical pin path)"<<std::endl;
    }
    void flush(){sd.flush();}
};
constexpr const char* rtl_name="Board-facing FPGA RTL (dual clock, SPI pins)";
#elif !defined(MGK1_DIFF_EMULATOR_ONLY)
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
    unsigned x()const{return top.rootp->top__DOT__native_x;}
    unsigned y()const{return top.rootp->top__DOT__native_y;}
    std::uint32_t rgb()const{return top.rgb;}
    Screen display(){return capture_raster(*this,1);}
    bool reu_busy()const{return top.rootp->top__DOT__reu__DOT__busy;}
    unsigned reu_op()const{return top.rootp->top__DOT__reu__DOT__operation;}
    unsigned reu_source()const{return top.rootp->top__DOT__reu__DOT__reu_cfg;}
    unsigned reu_video()const{
        return (unsigned(top.rootp->top__DOT__reu__DOT__vram_hi)<<16)|
            top.rootp->top__DOT__reu__DOT__host_cfg;
    }
    unsigned reu_length()const{return top.rootp->top__DOT__reu__DOT__len_cfg;}
    unsigned reu_status()const{
        const auto* r=top.rootp;
        return (reu_busy()?1:0)|(r->top__DOT__reu__DOT__done?2:0)|(r->top__DOT__reu__DOT__error?4:0);
    }
    void check_spi()const{} // The native model's card is already wired to its SPI controller.
    void flush(){sd.flush();}
};
constexpr const char* rtl_name="Verilator RTL reference";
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
// Exercise the entire disk lifecycle using guest commands only; the
// saved program remains on the card until the other engine reopens it.
template<class E> void disk_save(E& e){
    type(e,"PRINT 2+2");screen(e,"PRINT 2+2\n 4\n");screen(e,"\nOK\n");
    e.advance(10000);
    type(e,"CATALOG");screen(e,"GRAPHICS.   /");screen(e,"\nOK\n");e.advance(10000);
    ok(e,"MKDIR \"DIFF\"");ok(e,"CHDIR \"DIFF\"");ok(e,"NEW");
    type(e,"10 PRINT \"CROSS ENGINE OK\"");screen(e,"10 PRINT \"CROSS ENGINE OK\"\n");e.advance(20000);
    ok(e,"SAVE \"CHECK.BAS\"");ok(e,"NEW");ok(e,"LOAD \"CHECK.BAS\"");
    type(e,"RUN");screen(e,"RUN\nCROSS ENGINE OK\n");screen(e,"\nOK\n");e.advance(10000);
    ok(e,"CHDIR \"..\"");
    e.check_spi();e.flush();
    std::cout<<"Original BASIC boot, typed arithmetic, CATALOG, mkdir, save/load/run: PASS"<<std::endl;
}
Bytes rgb_bytes(const Screen& pixels){
    Bytes bytes;bytes.reserve(pixels.size()*3);
    for(auto c:pixels){
        bytes.push_back(static_cast<std::uint8_t>(c));
        bytes.push_back(static_cast<std::uint8_t>(c>>8));
        bytes.push_back(static_cast<std::uint8_t>(c>>16));
    }
    return bytes;
}
// Type the same checked-in demo offered to interactive users. No SD
// preload update is needed to exercise the new guest ABI before merge.
template<class E> void affine_demo(E& e,Snapshot& result){
    ok(e,"NEW");
    std::ifstream program("GRAPHICS/affine.bas");
    require(bool(program),"missing affine BASIC demo");
    std::string line;
    while(std::getline(program,line)){type(e,line);e.advance(100000);}
    type(e,"RUN");
    // Interior samples of all four corner texels, computed from the
    // independently specified panel geometry. The skew's extreme corners
    // extend beyond the original square; the diamond has all four tips.
    constexpr std::array<std::array<unsigned,3>,16> corners{{
        {{33,29,2}},{{96,29,3}},{{33,92,5}},{{96,92,7}},
        {{224,29,2}},{{161,29,3}},{{224,92,5}},{{161,92,7}},
        {{64,131,2}},{{113,180,3}},{{15,180,5}},{{64,229,7}},
        {{143,149,2}},{{206,149,3}},{{178,212,5}},{{241,212,7}}
    }};
    wait(e,[&]{
        if(e.mode()!=0||e.gdc_status()!=2||e.reu(221)!=255||e.vram(0x10000)!=6)
            return false;
        for(const auto& p:corners)
            if(e.vram(0x10000+p[1]*256+p[0])!=p[2])return false;
        return true;
    },"affine SCALE/MIRROR/ROTATE/SHEAR all 16 corner texels",20000000,4096);
    e.advance(200000);
    result["AFFINE indexed framebuffer"]=frame(e,1);
    result["AFFINE rendered RGB"]=rgb_bytes(e.display());
    for(unsigned i=0;i<222;++i)result["AFFINE REU input"].push_back(e.reu(i));
    e.key('X');wait(e,[&]{return e.mode()==1&&e.console().find("OK\n")!=std::string::npos;},"affine key exit");
    e.advance(20000);
    std::cout<<"AFFINE: four transforms, binary list, rendered frame and key exit PASS"<<std::endl;
}
template<class E> void sprite_demo(E& e,Snapshot& result){
    ok(e,"LOAD \"SPACE.BAS\"");type(e,"RUN");
    constexpr unsigned base=0x3f900;
    // Require all four real descriptors, observe both animation glyphs,
    // and reach the programmed endpoint, without comparing transient phase.
    std::array<unsigned,4> glyph_seen{};
    std::array<bool,4> movement_seen{};
    wait(e,[&]{
        bool finished=true;
        for(unsigned n=0;n<4;++n){
            unsigned d=base+n*16;
            if((e.vram(d+5)&1)&&e.vram(d+3)==0x60&&e.vram(d+1)==40+40*n){
                auto glyph=e.vram(d+2),sx=e.vram(d);
                if(glyph==0||glyph==8)glyph_seen[n]|=1u<<(glyph/8);
                if(sx>0&&sx<240)movement_seen[n]=true;
            }
            finished=finished&&(e.vram(d+5)&1)&&e.vram(d)==240&&
                e.vram(d+1)==40+40*n&&glyph_seen[n]==3&&movement_seen[n];
        }
        return finished;
    },"SPACE four moving/animating sprites reach target",40000000,8192);
    for(unsigned i=0;i<16;++i){
        auto byte=e.vram(0x6000+i);require(byte==255-i*8,"SPACE glyph data mismatch");
        result["SPACE glyph data"].push_back(static_cast<std::uint8_t>(byte));
    }
    auto pixels=e.display();
    for(unsigned n=0;n<4;++n){
        require(pixels[(40+40*n)*256+240]==0xffffffffu,"SPACE sprite output missing at target");
        result["SPACE endpoints"].push_back(static_cast<std::uint8_t>(e.vram(base+16*n)));
        result["SPACE endpoints"].push_back(static_cast<std::uint8_t>(e.vram(base+16*n+1)));
    }
    e.key('X');wait(e,[&]{
        if(e.mode()!=1||e.console().find("RUN\n\nOK\n")==std::string::npos)return false;
        for(unsigned n=0;n<4;++n)if(e.vram(base+16*n+5)&1)return false;
        return true;
    },"SPACE key exit and disabled sprites");
    e.advance(10000);
    std::cout<<"SPACE.BAS: movement, both glyphs, four rendered endpoint pixels, key exit PASS"<<std::endl;
}
template<class E> void slideshow(E& e,Snapshot& result){
    ok(e,"LOAD \"DMASHOW.BAS\"");
    Bytes palette(768);
    for(unsigned i=0;i<palette.size();++i)palette[i]=e.vram(0x3fd00+i);
    type(e,"RUN");
    unsigned seen=0;std::array<Bytes,4> pages;
    // Initial generation is expensive. Wait for each real playback DMA
    // rather than relying on the same frame/time across clock domains.
    for(unsigned n=0;n<4;++n){
        wait(e,[&]{
            if(!e.reu_busy()||e.reu_op()!=4)return false;
            unsigned addr=e.reu_source();
            require(addr<262144 && addr%65536==0,"DMASHOW invalid REU source");
            return !(seen&(1u<<(addr/65536)));
        },"DMASHOW playback DMA",n==0?150000000:12000000,4096);
        unsigned slot=e.reu_source()/65536;
        require(e.reu_video()==65536&&e.reu_length()==61440,"DMASHOW DMA descriptor mismatch");
        wait(e,[&]{return !e.reu_busy();},"DMASHOW DMA completion",2000000,256);
        require(e.mode()==0&&e.reu_status()==2,"DMASHOW completion/error status");
        pages[slot].resize(61440);
        for(unsigned i=0;i<61440;++i)pages[slot][i]=e.reu(slot*65536+i);
        require(frame(e,1)==pages[slot],"DMASHOW displayed page differs from REU");
        require(std::count_if(pages[slot].begin(),pages[slot].end(),[](auto c){return c!=0;})>40000,
                "DMASHOW empty playback page");
        seen|=1u<<slot;
        std::cout<<"DMASHOW playback slot "<<slot<<" verified"<<std::endl;
    }
    require(seen==15,"DMASHOW missing playback pages");
    for(unsigned n=0;n<4;++n)
        for(unsigned p=0;p<n;++p)require(pages[n]!=pages[p],"DMASHOW duplicate pages");
    for(unsigned n=0;n<4;++n)
        result["DMASHOW REU page "+std::to_string(n)]=std::move(pages[n]);
    e.key('X');
    // MODE 1 happens before the BASIC palette-restore loop. An old OK
    // prompt may already be visible, so require the new RUN prompt and
    // every palette byte, not a fixed delay after switching video mode.
    wait(e,[&]{
        if(e.mode()!=1||e.console().find("RUN\n\nOK\n")==std::string::npos)return false;
        for(unsigned i=0;i<palette.size();++i)if(e.vram(0x3fd00+i)!=palette[i])return false;
        return true;
    },"DMASHOW palette restore and fresh BASIC prompt",15000000,8192);
    e.advance(10000);
    std::cout<<"DMASHOW.BAS: four REU playback pages and palette restore PASS"<<std::endl;
}
template<class E> Snapshot workloads(const Path& image,bool boot_only){
    E e(image);boot(e);Snapshot result;
    disk_save(e);
    if(boot_only)return result;
    auto regression=[&](const std::string& name,const std::string& expected){
        ok(e,"LOAD \""+name+"\"");type(e,"RUN");screen(e,expected+"\n");screen(e,"\nOK\n");e.advance(20000);
        result[name]=Bytes(expected.begin(),expected.end());
        std::cout<<name<<": "<<expected<<std::endl;
    };
    ok(e,"CHDIR \"TESTS\"");
    regression("ALL.BAS","PASS 17  FAIL 0");
    regression("REU.BAS","PASS 10  FAIL 0");
    regression("LIST.BAS","LIST PASS 5  FAIL 0");
    regression("AFFINE.BAS","AFFINE PASS 8  FAIL 0");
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
    result["GDCLIST rendered RGB"]=rgb_bytes(e.display());
    for(unsigned i=0;i<25;++i)result["GDCLIST REU input"].push_back(e.reu(i));
    e.key('X');screen(e,"\nOK\n");e.advance(10000);
    std::cout<<"GDCLIST framebuffer captured"<<std::endl;

    affine_demo(e,result);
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
    sprite_demo(e,result);
    slideshow(e,result);
    e.check_spi();e.flush();
    return result;
}
template<class E> void reopen(const Path& card){
    E e(card);boot(e);ok(e,"CHDIR \"DIFF\"");ok(e,"LOAD \"CHECK.BAS\"");
    type(e,"RUN");screen(e,"RUN\nCROSS ENGINE OK\n");screen(e,"\nOK\n");e.advance(10000);
    ok(e,"DELETE \"CHECK.BAS\"");ok(e,"CHDIR \"..\"");ok(e,"RMDIR \"DIFF\"");
    type(e,"CLS");
    wait(e,[&]{auto c=e.console();return e.mode()==1&&c.find("OK\n")!=std::string::npos&&
        c.find("DIFF")==std::string::npos;},"clear screen after directory removal");
    e.advance(10000);
    type(e,"CATALOG");screen(e,"GRAPHICS.   /");screen(e,"\nOK\n");e.advance(20000);
    require(e.console().find("DIFF")==std::string::npos,"deleted directory still catalogued");
    e.check_spi();e.flush();
    std::cout<<"Cross-engine LOAD/RUN, DELETE, RMDIR and CATALOG: PASS"<<std::endl;
}
#ifndef MGK1_DIFF_EMULATOR_ONLY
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
#endif
}
int main(int argc,char** argv){
    try{
        bool boot_only=argc==2&&std::string(argv[1])=="--boot-only";
        require(argc==1||boot_only,"usage: differential [--boot-only]");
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
        auto expected=workloads<Emu>(a,boot_only);
#ifndef MGK1_DIFF_EMULATOR_ONLY
        std::cout<<"=== "<<rtl_name<<" ==="<<std::endl;
        auto actual=workloads<Rtl>(b,boot_only);
        for(const auto& [name,bytes]:expected)compare(name,bytes,actual.at(name));
        compare("persistent SD image",read_file(a),read_file(b));
        reopen<Rtl>(a);reopen<Emu>(b);
        compare("persistent SD image after cross-engine cleanup",read_file(a),read_file(b));
        std::cout<<"Cross-engine SD reopen: PASS\n"
                 <<(boot_only?"Boot/SPI differential: PASS":"Differential regression: PASS")<<std::endl;
#else
        reopen<Emu>(a);
        std::cout<<"Emulator-only guest workload: PASS (no RTL comparison)"<<std::endl;
#endif
        return 0;
    }catch(const std::exception& e){std::cerr<<"Differential regression: FAIL: "<<e.what()<<'\n';return 1;}
}
