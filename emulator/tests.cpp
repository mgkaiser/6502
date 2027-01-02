#include "machine.hpp"
#include "status.hpp"
#include "../native/sd_backing.hpp"
#include <iostream>
#include <algorithm>
#include <chrono>
#include <cmath>
#include <fstream>
#include <functional>
#include <stdexcept>

using namespace mgk;
#define CHECK(c) do { if(!(c))throw std::runtime_error("line "+std::to_string(__LINE__)+": " #c); } while(false)

struct Flat : Bus {
    std::array<u8,65536> mem{};
    u8 read(u16 a) override{return mem[a];}
    void write(u16 a,u8 v)override{mem[a]=v;}
};
void status_tests(){
    auto full=status_rate(4000000,49,0.5,Machine::master_hz,8);
    CHECK(full.percent==100&&full.effective_mhz==8&&full.fps==98);
    CHECK(status_text(8,full)=="CPU 8MHZ 100% (8.00MHZ) | FPS 98.0");
    auto slow=status_rate(2000000,25,0.5,Machine::master_hz,4);
    CHECK(slow.percent==50&&slow.effective_mhz==2&&slow.fps==50);
    auto fast=status_rate(20000000,240,0.5,Machine::master_hz,2);
    CHECK(fast.percent==500&&fast.effective_mhz==10&&fast.fps==480);
    auto zero=status_rate(4000000,49,0,Machine::master_hz,8);CHECK(zero.percent==0&&zero.fps==0);
    // Test width bounds, glyph visibility, separator and background.
    auto maximum=status_text(8,{1e7,1e7,1e7});
    CHECK(maximum.size()*6+3<=status_width);
    CHECK(std::all_of(maximum.begin(),maximum.end(),[](char c){
        auto glyph=status_glyph(c);
        return c==' '||std::any_of(glyph.begin(),glyph.end(),[](unsigned x){return x!=0;});
    }));
    auto pixels=status_pixels(status_text(8,full));
    CHECK(std::all_of(pixels.begin(),pixels.begin()+status_width,[](u32 v){return v==status_border;}));
    CHECK(pixels[status_width]==status_bg&&std::count(pixels.begin(),pixels.end(),status_fg)>100);
    CHECK(status_initial(1)=="CPU 1MHZ --% (--MHZ) | FPS --");
    std::cout<<"Host status bar speed, FPS, limits and glyph raster: PASS\n";
}
void cpu_tests(){
    Flat b;Cpu c(b);
    b.mem[0xfffc]=0x00;b.mem[0xfffd]=0x02;c.reset();
    auto put=[&](std::initializer_list<u8> seq){c.pc=0x200;std::copy(seq.begin(),seq.end(),b.mem.begin()+0x200);};
    put({0xa9,0x7f,0x69,1,0x85,0x20});CHECK(c.step()==2);CHECK(c.step()==2);
    CHECK(c.a==0x80&&(c.p&Cpu::V)&&(c.p&Cpu::N)&&!(c.p&Cpu::C));c.step();CHECK(b.mem[0x20]==0x80);
    put({0xf8,0x18,0xa9,0x99,0x69,1,0xe9,1,0xd8});
    c.step();c.step();c.step();CHECK(c.step()==3);CHECK(c.a==0&&(c.p&Cpu::C)&&(c.p&Cpu::Z));
    CHECK(c.step()==3);CHECK(c.a==0x99&&!(c.p&Cpu::C));c.step();
    put({0xa2,1,0xbd,0xff,0x12,0x9e,0xff,0x12});b.mem[0x1300]=0x42;
    c.step();CHECK(c.step()==5&&c.a==0x42);CHECK(c.step()==5&&b.mem[0x1300]==0);
    put({0xb2,0xff});b.mem[0xff]=0x34;b.mem[0]=0x12;b.mem[0x1234]=0xab;
    CHECK(c.step()==5&&c.a==0xab);
    put({0x20,0x00,0x03});b.mem[0x300]=0x60;auto sp=c.s;c.step();CHECK(c.pc==0x300);c.step();CHECK(c.pc==0x203&&c.s==sp);
    put({0x6c,0xff,0x12});b.mem[0x12ff]=0x22;b.mem[0x1300]=0x33;CHECK(c.step()==6&&c.pc==0x3322);
    put({0x89,0x40});c.a=0x40;c.p=Cpu::N|Cpu::V|Cpu::U;CHECK(c.step()==2&&!(c.p&Cpu::Z)&&(c.p&Cpu::V)&&(c.p&Cpu::N));
    // IRQ stack frame, D cleared on CMOS entry, RTI restores flags and PC.
    b.mem[0xfffe]=0x00;b.mem[0xffff]=0x04;b.mem[0x400]=0x40;c.pc=0x3456;c.p=Cpu::D|Cpu::U;
    CHECK(c.step(true)==7&&c.pc==0x400&&(c.p&Cpu::I)&&!(c.p&Cpu::D));
    CHECK(!(b.mem[0x100|u8(c.s+1)]&Cpu::B));c.step();CHECK(c.pc==0x3456&&(c.p&Cpu::D));
    put({0x00,0xea});c.step();CHECK(b.mem[0x100|u8(c.s+1)]&Cpu::B);c.step();CHECK(c.pc==0x202);
    put({0x80,0xfe});CHECK(c.step()==3&&c.pc==0x200);
    c.pc=0x2fd;b.mem[0x2fd]=0x80;b.mem[0x2fe]=1;CHECK(c.step()==4&&c.pc==0x300);
}
void machine_tests(){
    Machine m;m.rom.fill(0xea);m.rom[0]=1;m.rom[0x2000]=2;m.rom[0x1e000]=3;m.reset();
    CHECK(m.read(0xc000)==1&&m.read(0xe000)==3);
    m.write(0xbffd,1);CHECK(m.read(0xc000)==2&&m.read(0xe000)==3);
    m.write(0xbffd,16);CHECK(m.read(0xc000)==0xea);m.write(0xc000,0);CHECK(m.read(0xc000)==0xea);
    m.write(0xbeff,123);CHECK(m.read(0xbeff)==123&&m.read(0xbfee)==0xff);
    m.write(0xbff0,0xff);m.write(0xbff1,0xff);m.write(0xbff2,0xff);
    m.write(0xbff3,123);CHECK(m.vram[0x3ffff]==123&&m.pointer==0);
    m.write(0xbff4,0);m.write(0xbff3,42);CHECK(m.pointer==256&&m.vram[0]==42);
    m.write(0xbff0,0);m.write(0xbff1,0);CHECK(m.read(0xbff3)==42&&m.pointer==256);
    CHECK(m.key(3)&&m.read(0xbff9)==3&&m.read(0xbff8)==3&&m.read(0xbff9)==0);
    for(int i=0;i<16;++i){CHECK(m.key('A'));}
    CHECK(!m.key('B'));m.write(0xbffa,2);CHECK(m.keys.empty());
    CHECK(m.key(0x1c)&&m.nmi_pending&&m.keys.empty());
    m.write(0xbf90,2);m.write(0xbf92,1);m.advance(2);CHECK(!(m.pending&(1u<<9)));
    m.advance(1);CHECK(m.pending&(1u<<9));CHECK(m.read(0xbf92)==0);
    m.write(0xbf85,2);CHECK(m.read(0xbf8c)==9);m.write(0xbf89,2);CHECK(m.read(0xbf8c)==255);
    m.write(0xbf90,1);m.write(0xbf92,3);m.advance(9);CHECK(m.timers[0].count==0&&m.pending&(1u<<9));
    m.write(0xbfff,0x81);m.advance(240*309);CHECK(m.frames==1&&(m.pending&1)&&m.active_page==1);
    m.vram[0x10000]=4;m.vram[0x3fd0c]=0x12;m.vram[0x3fd0d]=0x34;m.vram[0x3fd0e]=0x56;
    CHECK(m.render()[0]==0xff563412);
    m.write(0xbfff,0x40);m.write(0xbff5,1);m.vram[0]=1;m.vram[0x400]=4;m.vram[0x408]=0;
    m.vram[0x1808]=128;CHECK(m.render()[0]==0xff563412);CHECK(m.render()[1]!=0xff563412);
}
void blitter_tests(){
    Machine m;m.reset();
    auto put16=[&](u16 a,u16 v){m.write(a,u8(v));m.write(a+1,u8(v>>8));};
    auto put18=[&](u16 a,u32 v){put16(a,u16(v));m.write(a+2,u8(v>>16));};
    put18(0xbf27,0x100);put18(0xbf2a,0x3ffff);
    put16(0xbf2d,3);put16(0xbf2f,2);put16(0xbf31,4);put16(0xbf33,5);
    m.vram[0x100]=1;m.vram[0x101]=2;m.vram[0x102]=3;
    m.vram[0x104]=4;m.vram[0x105]=5;m.vram[0x106]=6;
    m.write(0xbf26,1);CHECK(m.read(0xbf26)==1);m.advance(1);CHECK(m.vram[0x3ffff]==0);
    m.advance(2);CHECK(m.read(0xbf26)==1&&m.vram[0x3ffff]==1&&m.vram[0]==2);
    // Busy start is ignored; register writes do not change latched parameters.
    m.write(0xbf35,99);m.write(0xbf26,3);m.advance(4);
    CHECK(m.read(0xbf26)==0&&m.vram[1]==3&&m.vram[4]==4&&m.vram[5]==5&&m.vram[6]==6);
    put18(0xbf2a,0x200);put16(0xbf2d,2);put16(0xbf2f,1);m.write(0xbf35,0xaa);
    m.write(0xbf26,3);m.advance(1);
    // CPU VRAM port steals one master cycle; the blit must remain busy.
    m.write(0xbff3,0x33);m.advance(1);CHECK(m.read(0xbf26)==1&&m.vram[0x200]==0);
    m.advance(2);CHECK(m.read(0xbf26)==0&&m.vram[0x200]==0xaa&&m.vram[0x201]==0xaa);
    put16(0xbf2d,0);m.write(0xbf26,3);CHECK(m.read(0xbf26)==0);
    std::cout<<"Blitter copy/fill, wrap, stride, busy, CPU-port priority: PASS\n";
}
void sprite_tests(){
    Machine m;m.reset();
    auto vput=[&](u32 address,std::initializer_list<u8> bytes){
        m.write(0xbff0,u8(address));m.write(0xbff1,u8(address>>8));
        m.write(0xbff2,u8(address>>16));m.write(0xbff4,1);
        for(auto v:bytes)m.write(0xbff3,v);
    };
    auto sprite=[&](unsigned n,u8 x,u8 y,u32 ptr,u8 flags,u8 c1=1,u8 c2=2,u8 c3=3){
        vput(0x3f900+16*n,{x,y,u8(ptr),u8(ptr>>8),u8(ptr>>16),flags,c1,c2,c3});
    };
    // Keep the frame-sized return value in one helper's stack frame rather
    // than allowing the optimizer to inline a separate temporary per check.
    std::function<u32(unsigned,unsigned)> pixel=[&](unsigned x,unsigned y){
        return m.render()[y*256+x]&255;
    };
    for(unsigned i=0;i<256;++i)m.vram[0x3fd00+i*3]=u8(i);
    m.write(0xbf02,1); // bitmap base $10000
    vput(0x20000,{0x81,0x40,0,0,0,0,0,0x20});
    vput(0x20008,{0x6c,0,0,0,0,0,0,0});
    sprite(0,10,10,0x20000,1);
    CHECK(pixel(10,10)==1&&pixel(17,10)==1&&pixel(11,10)==0&&pixel(11,11)==1);
    sprite(0,10,10,0x20000,1|2|4|16|32);
    CHECK(pixel(20,10)==1&&pixel(21,11)==1&&pixel(19,10)==0&&pixel(25,24)==1);
    sprite(0,10,10,0x20008,1|8);
    CHECK(pixel(10,10)==1&&pixel(11,10)==1&&pixel(12,10)==2&&pixel(13,10)==2);
    CHECK(pixel(14,10)==3&&pixel(15,10)==3&&pixel(16,10)==0);
    sprite(0,10,10,0x20008,1|8|2|16);
    CHECK(pixel(10,10)==0&&pixel(13,10)==0&&pixel(14,10)==3&&pixel(17,10)==3);
    CHECK(pixel(18,10)==2&&pixel(21,10)==2&&pixel(22,10)==1&&pixel(25,10)==1);
    // Clipped edges, screen-relative position under background scroll, 18-bit image wrap.
    sprite(0,254,239,0x20000,1|2|4);
    CHECK(pixel(254,239)==1&&pixel(255,239)==1&&pixel(0,239)==0);
    m.write(0xbf15,5);CHECK(pixel(254,239)==1);m.write(0xbf15,0);
    vput(0x3ffff,{0x80,0x40});
    sprite(0,20,20,0xfffff,1);
    CHECK(pixel(20,20)==1&&pixel(21,21)==1);
    // Lower index wins. Its behind-background flag hides it, not just
    // exposing the otherwise obscured higher-index sprite.
    vput(0x20010,{0xff,0xff,0xff,0xff,0xff,0xff,0xff,0xff});
    sprite(63,30,30,0x20010,1,3);
    sprite(0,30,30,0x20010,1|64,2);
    m.vram[0x10000+30*256+30]=4;
    CHECK(pixel(30,30)==4&&pixel(31,30)==2);
    sprite(0,30,30,0x20010,1,0);
    CHECK(pixel(30,30)==0&&pixel(31,30)==0); // palette zero is opaque
    // No display call is needed for the next-line collision prefetch.
    m.advance(29*Machine::line_cycles+4);CHECK(m.read(0xbf1d)==0&&m.read(0xbf24)==0);
    m.advance(252);
    CHECK(m.read(0xbf1d)==1&&m.read(0xbf24)==0x80&&!(m.pending&128));
    m.write(0xbf25,2);m.advance(1);CHECK(m.pending&128);
    m.write(0xbf84,128);CHECK(m.read(0xbf8c)==7);
    m.write(0xbf88,128);CHECK(m.pending&128);
    m.write(0xbf25,3);CHECK(m.read(0xbf25)==3&&m.read(0xbf1d)==0&&m.read(0xbf24)==0);
    m.write(0xbf88,128);CHECK(!(m.pending&128));
    m.advance(Machine::line_cycles);CHECK(m.read(0xbf1d)==1&&m.read(0xbf24)==0x80&&(m.pending&128));
    sprite(0,30,30,0x20010,0);sprite(63,30,30,0x20010,0);
    m.advance(2*Machine::line_cycles);CHECK(m.read(0xbf1d)==1&&m.read(0xbf24)==0x80);
    m.write(0xbf25,1);m.write(0xbf88,128);CHECK(!(m.pending&128));
    // All descriptor slots, collision bytes, and three-plus participants.
    for(unsigned n=0;n<64;++n)sprite(n,60,50,0x20010,1,u8(n+1));
    CHECK(pixel(60,50)==1);
    m.advance((50-m.line)*Machine::line_cycles);
    for(unsigned i=0;i<8;++i){CHECK(m.read(0xbf1d+i)==255);}
    m.write(0xbf1d,0);CHECK(m.read(0xbf1d)==255); // read-only
    m.reset();CHECK(m.read(0xbf1d)==0&&m.read(0xbf24)==0&&!(m.pending&128));
    // Behind-foreground in tile modes uses glyph code, not palette index.
    for(unsigned i=0;i<256;++i)m.vram[0x3fd00+i*3]=u8(i);
    vput(0x20010,{0xff,0xff,0xff,0xff,0xff,0xff,0xff,0xff});
    sprite(5,0,0,0x20010,1|64,3);
    m.vram[0]=1;m.vram[0x400]=0;m.vram[0x800]=4;m.vram[0x1808]=0x80;
    m.write(0xbff5,1);CHECK(pixel(0,0)==0&&pixel(1,0)==3);
    m.write(0xbff5,2);CHECK(pixel(0,0)==0&&pixel(1,0)==0&&pixel(2,0)==3);
    // Transparent holes never collide even if the sprite rectangles overlap.
    sprite(5,0,1,0x20000,1);sprite(6,0,1,0x20008,1);
    vput(0x20000,{0x80,0,0,0,0,0,0,0});vput(0x20008,{0x40,0,0,0,0,0,0,0});
    m.advance(Machine::line_cycles);CHECK(m.read(0xbf1d)==0);
    // Blitter writes to the descriptor flags update the active mask too.
    m.write(0xbf2a,0x55);m.write(0xbf2b,0xf9);m.write(0xbf2c,3);
    m.write(0xbf2d,1);m.write(0xbf2f,1);m.write(0xbf35,0);m.write(0xbf26,3);
    m.advance(2);m.write(0xbff5,0);CHECK(pixel(0,1)==0);
    std::cout<<"64 sprites, priority, 1/2bpp, expansion/flip, clipping, tile foreground, sticky collisions/PIC: PASS\n";
}
void reu_tests(){
    Machine m;m.reset();
    auto config=[&](u32 host,u32 addr,unsigned length,u8 fill=0){
        m.write(0xbfc2,u8(host));m.write(0xbfc3,u8(host>>8));m.write(0xbfc9,u8(host>>16));
        m.write(0xbfc4,u8(addr));m.write(0xbfc5,u8(addr>>8));m.write(0xbfc6,u8(addr>>16));
        m.write(0xbfc7,u8(length));m.write(0xbfc8,u8(length>>8));m.write(0xbfcb,fill);
    };
    auto start=[&](unsigned op){m.write(0xbfc1,u8(128|op));};
    auto status=[&](){return m.read(0xbfc0);};
    CHECK(m.read(0xbfcc)==18&&m.read(0xbfc1)==0&&status()==0);
    m.write(0xbfc9,255);m.write(0xbfca,255);
    CHECK(m.read(0xbfc9)==3&&m.read(0xbfca)==1);
    config(0xbeff,0xffff,1);m.ram[0xbeff]=0x37;
    start(0);CHECK(status()==1);
    m.write(0xbfc0,6);m.write(0xbfc1,0x82);m.write(0xbfc4,0);m.write(0xbfca,0);
    CHECK(status()==1&&m.read(0xbfc4)==255&&m.read(0xbfca)==1);
    m.advance(1);CHECK(status()==1&&m.reu_memory[0xffff]==0);
    m.advance(1);CHECK(status()==2&&m.reu_memory[0xffff]==0x37&&(m.pending&8));
    CHECK(m.read(0xbfc2)==255&&m.read(0xbfc3)==0xbe&&m.read(0xbfc7)==1);
    m.write(0xbf84,8);CHECK(m.read(0xbf8c)==3);
    m.write(0xbf88,8);CHECK(!(m.pending&8)&&status()==2);
    m.write(0xbfc0,2);CHECK(status()==0);
    // Main-RAM transfers stall instructions, even at reduced CPU speed;
    // master-clock timers and pending interrupts continue.
    m.write(0xbfca,0);m.write(0xbfed,1);m.cpu.pc=0x200;m.ram[0x200]=0xea;
    m.ram[0x201]=0xea;config(0x300,0xffff,2);m.reu_memory[0x10000]=0x38;
    m.write(0xbf90,1);m.write(0xbf92,1);
    start(1);auto c=m.cycles,ins=m.instructions;m.step();
    CHECK(m.cycles==c+4&&m.instructions==ins&&m.cpu.pc==0x200);
    CHECK(m.ram[0x300]==0x37&&m.ram[0x301]==0x38&&status()==2&&(m.pending&(1u<<9)));
    m.step();CHECK(m.cycles==c+20&&m.cpu.pc==0x201&&m.instructions==ins+1);
    // The CPU instruction which starts DMA completes first, then RDY stalls.
    m.write(0xbfed,8);config(0x300,0x11000,2);
    m.cpu.pc=0x220;m.cpu.a=0x80;m.ram[0x220]=0x8d;m.ram[0x221]=0xc1;m.ram[0x222]=0xbf;
    m.step();CHECK(m.cpu.pc==0x223&&status()==1&&m.reu_memory[0x11000]==0);
    m.step();CHECK(m.cpu.pc==0x223&&status()==2&&m.reu_memory[0x11000]==0x37);
    // Fill runs concurrently; zero length represents exactly 64 KiB.
    config(0x3ffff,0x30000,0,0xa5);start(2);
    m.cpu.pc=0x200;ins=m.instructions;m.step();
    CHECK(m.cpu.pc==0x201&&m.instructions==ins+1&&status()==1&&m.reu_memory[0x30000]==0xa5);
    m.advance(131072-3);CHECK(status()==1&&m.reu_memory.back()==0);
    m.advance(1);CHECK(status()==2&&m.reu_memory.back()==0xa5&&m.reu_memory[0x2ffff]==0);
    // Range checks: RAM I/O/ROM, VRAM wrap, REU end and full 24-bit overflow.
    m.write(0xbfca,1);
    for(auto op:{0u,1u,3u,4u,2u,128u}){
        u32 host=op<2?0xbeff:0x3ffff,addr=op==2?0x3ffff:0;
        config(host,addr,2);start(op==128?5:op);
        CHECK(status()==4&&(m.pending&8));
        m.write(0xbfc0,2);CHECK(status()==4);m.write(0xbfc0,4);m.write(0xbf88,8);
        CHECK(status()==0&&!(m.pending&8));
    }
    config(0xc000,0,1);start(0);CHECK(status()==4);
    config(0,0xffffff,1);start(2);CHECK(status()==4);
    CHECK(m.reu_memory[0]==0&&m.reu_memory.back()==0xa5);
    m.write(0xbf88,8);m.write(0xbfca,0);
    // VRAM reads cross 64 KiB; CPU pointer and increment stay independent.
    for(unsigned i=0;i<4;++i)m.vram[0x1fffe + i]=u8(50+i);
    config(0x1fffe,0x2fffe,4);start(3);
    m.write(0xbff0,0x22);m.write(0xbff1,0x33);m.write(0xbff2,3);m.write(0xbff4,5);
    m.write(0xbff3,0x77);m.advance(1);CHECK(status()==1&&!m.reu.write_phase);
    m.advance(7);CHECK(status()==1);
    m.advance(1);CHECK(status()==2&&m.pointer==0x33327&&m.increment==5);
    for(unsigned i=0;i<4;++i){CHECK(m.reu_memory[0x2fffe + i]==50+i);}
    config(0x3fffc,0x2fffe,4);start(4);m.advance(1);
    CHECK(m.vram[0x3fffc]==0&&m.reu.write_phase);
    m.read(0xbff3);m.advance(1);CHECK(m.vram[0x3fffc]==0&&status()==1);
    m.advance(7);CHECK(status()==2&&m.vram[0x3ffff]==53&&m.pointer==0x3332c);
    // DMA writes through the sprite-descriptor update path, not raw VRAM.
    m.reu_memory[0x100]=1;m.vram[0x20000]=128;m.vram[0x3fd03]=99;
    m.vram[0x3f902]=0;m.vram[0x3f903]=0;m.vram[0x3f904]=2;m.vram[0x3f906]=1;
    config(0x3f905,0x100,1);start(4);m.advance(2);
    CHECK((m.render()[0]&255)==99);
    // On the REU's non-port phase, a blitter may advance. REU writes
    // claim the port even when another engine is already busy.
    m.reu_memory[0x500]=0x30;m.reu_memory[0x501]=0x31;
    auto put16=[&](u16 a,u16 v){m.write(a,u8(v));m.write(a+1,u8(v>>8));};
    put16(0xbf2a,0x500);m.write(0xbf2c,2);put16(0xbf2d,2);put16(0xbf2f,1);
    m.write(0xbf35,0x41);m.write(0xbf26,3);
    m.advance(1);config(0x20510,0x500,2);start(4);
    m.advance(1);CHECK(m.vram[0x20500]==0x41&&m.vram[0x20510]==0);
    m.advance(1);CHECK(m.vram[0x20501]==0&&m.vram[0x20510]==0x30);
    m.advance(1);CHECK(!m.blit.busy&&m.vram[0x20501]==0x41);
    m.advance(1);CHECK(status()==2&&m.vram[0x20511]==0x31);
    // REU DMA > GDC on VRAM write phases, GDC may use the other phase.
    m.write(0xbf37,5);m.write(0xbf38,0);m.write(0xbf39,6);m.write(0xbf3a,0);
    m.write(0xbf3b,0x70);m.write(0xbf3c,0);m.write(0xbf3d,0);m.write(0xbf3e,1);
    m.write(0xbf36,1);m.advance(2);
    config(0x10005,0x500,2);start(4);
    m.advance(1);CHECK(m.vram[0x10005]==0x70);
    m.advance(1);CHECK(m.vram[0x10005]==0x30&&m.vram[0x10006]==0&&m.gdc.busy);
    m.advance(1);CHECK(m.vram[0x10006]==0x70&&!m.gdc.busy);
    m.advance(1);CHECK(m.vram[0x10006]==0x31&&status()==2);
    // Reset cancels DMA but preserves expansion memory. A geometry descriptor
    // crossing physical memory fails without a DMA IRQ.
    config(0,0,10,9);start(2);m.advance(2);m.reset();
    CHECK(status()==0&&m.reu_memory[0]==9&&m.reu_memory.back()==0xa5);
    m.write(0xbfca,1);m.write(0xbfcd,0xff);m.write(0xbfce,0xff);m.write(0xbfcf,0x83);
    CHECK(status()==4&&!(m.pending&8)&&m.unsupported_writes[0xcf]==0);
    m.write(0xbfc0,4);CHECK(status()==0);
    std::cout<<"REU DMA 5 commands, 64 KiB, bounds, CPU stall, IRQ, VRAM priority/reset: PASS\n";
}
void geometry_tests(){
    Machine m;m.reset();
    auto& mem=m.reu_memory;
    constexpr u32 d=0x300,src=0x400,dst=0x800;
    auto put16=[&](u32 a,int v){mem[a]=u8(v);mem[a+1]=u8(u16(v)>>8);};
    auto put24=[&](u32 a,u32 v){put16(a,int(v));mem[a+2]=u8(v>>16);};
    auto get16=[&](u32 a){return u16(mem[a]|(u16(mem[a+1])<<8));};
    auto xyz=[&](u32 a,int x,int y,int z){put16(a,x);put16(a+2,y);put16(a+4,z);};
    auto getxyz=[&](u32 a){return std::array<u16,3>{get16(a),get16(a+2),get16(a+4)};};
    auto identity=[&](u32 a){
        std::fill_n(mem.begin()+a,24,0);
        put16(a,256);put16(a+8,256);put16(a+16,256);
    };
    auto desc=[&](u32 source,u32 dest,unsigned count){
        std::fill_n(mem.begin()+d,44,0);
        put24(d,source);put24(d+3,dest);put16(d+6,int(count));identity(d+8);
        put16(d+32,100);put16(d+34,256);put16(d+36,128);put16(d+38,120);
        mem[d+40]=7;put24(d+41,0x10000);
    };
    auto status=[&](){return m.read(0xbfc0);};
    auto start=[&](u8 cmd,u32 ptr=0x300){
        m.write(0xbfcd,u8(ptr));m.write(0xbfce,u8(ptr>>8));m.write(0xbfcf,u8(cmd|(ptr>>16)));
    };
    auto wait=[&](unsigned expected){
        auto deadline=m.cycles+2000000;
        while(status()&1){CHECK(m.cycles<deadline);m.advance(64);}
        CHECK(status()==expected);
    };
    // Shared reu_tb.v projection fixture, actual DMA descriptors and payload.
    desc(src,dst,2);xyz(src,256,128,512);xyz(src+6,-512,-256,512);
    auto dma=[&](u16 host,u32 offset,unsigned size,u8 op){
        m.write(0xbfc2,u8(host));m.write(0xbfc3,u8(host>>8));m.write(0xbfc4,u8(offset));
        m.write(0xbfc5,u8(offset>>8));m.write(0xbfc6,u8(offset>>16));
        m.write(0xbfc7,u8(size));m.write(0xbfc8,u8(size>>8));m.write(0xbfc1,u8(128|op));wait(2);
    };
    std::copy_n(mem.begin()+d,44,m.ram.begin()+0x3000);
    std::copy_n(mem.begin()+src,12,m.ram.begin()+0x3100);
    std::fill_n(mem.begin()+d,44,0);std::fill_n(mem.begin()+src,12,0);
    dma(0x3000,d,40,0);dma(0x3100,src,12,0);
    m.write(0xbfca,1);m.pending=0;start(0xc0);
    CHECK(status()==1&&!m.reu.busy&&m.read(0xbfcd)==255&&m.read(0xbfcf)==255);
    m.write(0xbfc1,0x82);m.write(0xbfc0,6);m.write(0xbfce,255);
    // No RAM bus stall; timer, CPU and other devices continue.
    m.cpu.pc=0x200;m.ram[0x200]=0xea;auto ins=m.instructions;m.step();
    CHECK(m.instructions==ins+1&&m.cpu.pc==0x201&&status()==1);
    wait(2);CHECK(!(m.pending&8));
    dma(0x3200,dst,12,1);
    CHECK(getxyz(dst)==(std::array<u16,3>{178,145,512}));
    CHECK(getxyz(dst+6)==(std::array<u16,3>{28,70,512}));
    CHECK(std::equal(mem.begin()+dst,mem.begin()+dst+12,m.ram.begin()+0x3200));
    m.write(0xbf88,8);m.write(0xbfc0,2);CHECK(status()==0);
    // In-place transform: one negative fractional product must floor.
    desc(src,src,2);put16(d+8,128);xyz(src,-3,10,512);xyz(src+6,3,20,256);
    put16(d+26,1);start(0x80);wait(2);
    CHECK(getxyz(src)==(std::array<u16,3>{65535,10,512}));
    CHECK(getxyz(src+6)==(std::array<u16,3>{2,20,256}));
    desc(src,src+1,2);start(0x80);wait(4);
    desc(src,dst,2);xyz(src,2,3,4);xyz(src+6,32767,3,4);put16(d+26,1);
    std::fill_n(mem.begin()+dst,12,0xa5);start(0x80);wait(4);
    CHECK(getxyz(dst)==(std::array<u16,3>{3,3,4})&&mem[dst+6]==0xa5);
    desc(0xffffff,0xffffff,0);start(0x80);wait(2);
    desc(Machine::reu_capacity-5,dst,1);start(0x80);wait(4);
    desc(src,dst,1);xyz(src,-3,2,256);put16(d+34,0);start(0xc0);wait(2);
    CHECK(getxyz(dst)==(std::array<u16,3>{127,120,256}));
    xyz(src,0,0,0);start(0xc0);wait(4);
    xyz(src,32767,0,1);put16(d+32,65535);start(0xc0);wait(4);
    start(0xc0,Machine::reu_capacity-32);CHECK(status()==4);
    // Convex near-plane clipping, shared RTL triangle fixture.
    desc(src,dst,3);xyz(src,0,0,0);xyz(src+6,512,0,512);xyz(src+12,0,512,512);
    std::fill_n(mem.begin()+dst,127,0xa5);start(0xa0);wait(2);
    CHECK(mem[dst]==4&&getxyz(dst+1)==(std::array<u16,3>{128,220,256}));
    CHECK(getxyz(dst+7)==(std::array<u16,3>{228,120,256}));
    CHECK(mem[dst+25]==0xa5);start(0xb0);wait(2);CHECK(mem[dst]==0);
    put16(d+36,220);start(0xa8);wait(2);CHECK(mem[dst]==4);
    for(unsigned i=0;i<4;++i)CHECK(get16(dst+1+i*6)<=255&&get16(dst+3+i*6)<=239);
    start(0xac);wait(2);
    CHECK(mem[dst]==5&&mem[dst+1]==4&&mem[dst+5]==7&&mem[dst+8]==1&&mem[dst+17]==255);
    start(0xbc);wait(2);CHECK(mem[dst]==255);
    // Entirely behind, and exact near-plane points not duplicated.
    desc(src,dst,3);xyz(src,0,0,256);xyz(src+6,512,0,512);xyz(src+12,0,512,0);
    start(0xa0);wait(2);CHECK(mem[dst]==3);
    xyz(src,0,0,0);xyz(src+6,512,0,0);start(0xa0);wait(2);CHECK(mem[dst]==0);
    // A convex sixteen-gon with one vertex behind near depth -> 17 vertices,
    // split into 16 + fan triangle, sharing vertex zero and vertex 15.
    desc(src,dst,16);put16(d+32,60);
    for(unsigned i=0;i<16;++i){
        double a=2*std::acos(-1.0)*i/16;
        xyz(src+6*i,int(std::lround(240*std::cos(a))),int(std::lround(240*std::sin(a))),i?512:128);
    }
    start(0xac);wait(2);CHECK(mem[dst]==5&&mem[dst+1]==16&&mem[dst+41]==5&&mem[dst+42]==3);
    CHECK(mem[dst+9]==mem[dst+50]&&mem[dst+10]==mem[dst+51]&&mem[dst+39]==mem[dst+52]&&mem[dst+40]==mem[dst+53]&&mem[dst+56]==255);
    // Flat and object-local scenes, stable sorting, world lighting.
    constexpr u32 scene=0x1000,list=0x2000;
    auto face=[&](u32 at,int z,u8 color,bool reverse=false){
        mem[at]=3;mem[at+1]=color;
        xyz(at+2,-256,-256,z);xyz(at+8,reverse?-256:256,reverse?256:-256,z);
        xyz(at+14,reverse?256:-256,reverse?-256:256,z);
    };
    desc(scene,list,2);face(scene,512,9);face(scene+98,512,10);
    start(0xec);wait(2);
    CHECK(mem[list]==2&&mem[list+5]==7&&mem[list+9]==5&&mem[list+14]==9&&mem[list+29]==10&&mem[list+39]==255);
    face(scene+98,768,10);start(0xec);wait(2);CHECK(mem[list+14]==10);
    start(0xe4);wait(2);CHECK(mem[list+14]==9);
    mem[d+43]=0x81;face(scene,512,9,true);start(0xe4);wait(2);
    CHECK(mem[list+14]==11&&mem[list+29]==8&&mem[list+8]==1);
    mem[d+43]=0x41;face(scene,512,9);identity(scene+98);
    face(scene+122,512,10);identity(scene+122+98);
    put16(scene+122+120,256);
    start(0xec);wait(2);CHECK(mem[list+14]==10&&mem[list+29]==9);
    start(0xe4);wait(2);CHECK(mem[list+14]==9);
    // Reject an invalid unsorted face only after valid prior output; sorted
    // prepass fails before emitting clear. Reject scene overlap and bounds.
    mem[scene+122]=2;start(0xe4);wait(4);CHECK(mem[list]==2&&mem[list+24]==255);
    mem[list]=0xa5;start(0xec);wait(4);CHECK(mem[list]==0xa5);
    desc(scene,scene+2,1);start(0xe4);wait(4);
    desc(scene,list,257);start(0xe4);wait(4);
    // 256 faces is the inclusive maximum; ties remain in submission order.
    desc(0x4000,0x10000,256);
    for(unsigned i=0;i<256;++i)face(0x4000+98*i,512,u8(i));
    start(0xec);wait(2);
    for(unsigned i=0;i<256;++i)CHECK(mem[0x10000+9+15*i]==5&&mem[0x10000+14+15*i]==u8(i));
    CHECK(mem[0x10000+9+15*256]==255);
    desc(scene,list,1);mem[d+43]=0x11;start(0xe4);wait(4); // present without render
    // Test auto raster and page flip, compare to manual GDC list replay.
    desc(scene,list,1);face(scene,512,9);mem[d+40]=2;mem[d+43]=0x21;
    m.write(0xbf37,0x5a);m.write(0xbf3f,1);m.pending=0;
    start(0xe4);
    while(m.geometry.stage!=Machine::Geometry::Stage::Raster){CHECK(status()==1);m.advance(64);}
    CHECK(m.gdc.busy&&m.read(0xbf37)==0x5a);
    m.write(0xbf36,1);m.write(0xbfc1,0x82);m.write(0xbfc0,6);CHECK(status()==1);
    wait(2);CHECK((m.pending&16)&&!(m.pending&8)&&m.read(0xbf36)==2&&m.active_page==0);
    CHECK(m.vram[0x10000]==2&&m.vram[0x10000+80*256+88]==9);
    // Repeat same list to a different page manually and compare byte-for-byte.
    mem[d+43]=2;start(0xe4);wait(2);
    m.write(0xbf37,u8(list));m.write(0xbf38,u8(list>>8));m.write(0xbf39,0);
    m.write(0xbf3a,25);m.write(0xbf3b,0);m.write(0xbf36,0x19);
    while(m.gdc.busy)m.advance(64);
    CHECK(m.read(0xbf36)==2);
    CHECK(std::equal(m.vram.begin()+0x10000,m.vram.begin()+0x1f000,m.vram.begin()+0x20000));
    mem[d+43]=0x32;m.write(0xbf40,2);start(0xe4);
    while(m.geometry.stage!=Machine::Geometry::Stage::Present){CHECK(status()==1);m.advance(16);}
    CHECK(m.flip_pending&&m.active_page==0&&status()==1&&!m.gdc.busy);
    m.write(0xbfff,0x81);CHECK(m.target_page==2);wait(2);
    CHECK(m.active_page==2&&m.flip_done&&m.flip_override&&!m.flip_pending);
    start(0xe4);wait(4); // active page rejected, no flip
    CHECK(m.active_page==2&&!m.flip_pending);
    // A legal geometry allocation that would draw over the reserved
    // sprite/palette area is rejected by the automatic GDC stage.
    put24(d+41,0x230a00);m.pending=0;start(0xe4);wait(4);
    CHECK(m.read(0xbf36)==4&&(m.pending&16)&&!(m.pending&8)&&m.active_page==2);
    // Reset cancels in-flight geometry while preserving previously written REU.
    desc(src,dst,1);xyz(src,42,1,2);start(0x80);CHECK(status()==1);m.reset();
    CHECK(status()==0&&get16(src)==42&&!m.geometry.busy()&&m.unsupported_writes[0xcf]==0);
    std::cout<<"REU geometry: bulk/project, near/viewport clipping, cull/split, sorted/object/light scenes, auto render/flip, DMA/IRQ isolation: PASS\n";
}
void gdc_tests(){
    Machine m;m.reset();constexpr u32 base=0x10000;
    auto configure=[&](int x1,int y1,int x2,int y2,u8 color,u32 address=0x10000){
        std::array<u8,8> args{u8(x1),u8(y1),u8(x2),u8(y2),color,u8(address),u8(address>>8),u8(address>>16)};
        for(unsigned i=0;i<args.size();++i){m.write(0xbf37+i,args[i]);CHECK(m.read(0xbf37+i)==args[i]);}
    };
    auto pixel=[&](int x,int y){return m.vram[base+y*256+x];};
    auto start=[&](u8 op){m.write(0xbf36,u8(1|(op<<3)));CHECK(m.read(0xbf36)==1);};
    auto expect_done=[&](){CHECK(m.read(0xbf36)==2);};
    CHECK(m.read(0xbf36)==0&&m.read(0xbf3f)==0);
    // RTL half-major accumulator: shallow reverse and forward tie cases,
    // inclusive endpoints. Writes after setup cannot alter the active color.
    configure(1,1,5,3,17);m.write(0xbf3f,1);start(0);
    m.advance(2);CHECK(pixel(1,1)==0&&m.read(0xbf36)==1);
    m.write(0xbf3b,99);m.write(0xbf3f,0);m.advance(1);
    CHECK(pixel(1,1)==17&&m.read(0xbf36)==1);
    m.advance(4);expect_done();CHECK(m.pending&(1u<<4));
    CHECK(pixel(2,2)==17&&pixel(3,2)==17&&pixel(4,3)==17&&pixel(5,3)==17&&pixel(2,1)==0);
    m.write(0xbf36,2);CHECK(m.read(0xbf36)==0);
    m.write(0xbf88,16);CHECK(!(m.pending&(1u<<4)));
    configure(5,13,1,11,18);start(0);m.advance(7);expect_done();
    CHECK(pixel(5,13)==18&&pixel(4,12)==18&&pixel(3,12)==18&&pixel(2,11)==18&&pixel(1,11)==18);
    CHECK(!(m.pending&(1u<<4)));
    // Steep descending line and one-point degenerate line.
    configure(20,24,22,20,19);start(0);m.advance(7);expect_done();
    CHECK(pixel(20,24)==19&&pixel(21,23)==19&&pixel(21,22)==19&&pixel(22,21)==19&&pixel(22,20)==19);
    configure(30,31,30,31,20);start(0);m.advance(3);expect_done();CHECK(pixel(30,31)==20);
    // Busy starts set sticky error, but the first operation still completes.
    configure(2,50,5,50,21);start(0);m.advance(2);
    m.write(0xbf36,1);CHECK(m.read(0xbf36)==5);
    m.advance(4);CHECK(m.read(0xbf36)==6&&pixel(5,50)==21);
    m.write(0xbf36,6);CHECK(m.read(0xbf36)==0);
    // Reversed rectangle coordinates, interior left untouched, fill includes
    // all four boundaries; scan clipped rows without touching VRAM past end.
    configure(8,8,6,6,22);start(1);m.advance(11);expect_done();
    CHECK(pixel(6,6)==22&&pixel(8,8)==22&&pixel(7,7)==0&&pixel(6,7)==22);
    configure(8,8,6,6,23);start(2);m.advance(11);expect_done();CHECK(pixel(7,7)==23);
    configure(10,238,10,242,24);start(0);m.advance(7);expect_done();
    CHECK(pixel(10,238)==24&&pixel(10,239)==24&&m.vram[base+240*256+10]==0);
    // CPU port and active blitter take priority over a visible GDC write.
    configure(40,40,40,40,25);start(0);m.advance(2);
    m.write(0xbff3,0x33);m.advance(1);CHECK(m.read(0xbf36)==1&&pixel(40,40)==0);
    m.write(0xbf2a,0x00);m.write(0xbf2b,0x01);m.write(0xbf2c,0x02);
    m.write(0xbf2d,3);m.write(0xbf2f,1);m.write(0xbf35,0x34);
    m.write(0xbf26,3);m.advance(4);CHECK(!m.blit.busy&&m.read(0xbf36)==1&&pixel(40,40)==0);
    CHECK(m.vram[0x20100]==0x34&&m.vram[0x20102]==0x34);
    m.advance(1);expect_done();CHECK(pixel(40,40)==25);
    // Entire surface must fit below sprite descriptors and palette.
    configure(0,0,0,0,26,0x30901);m.write(0xbf3f,1);start(0);m.advance(2);
    CHECK(m.read(0xbf36)==4&&(m.pending&(1u<<4)));
    configure(0,0,0,0,26,0x40000);start(0);m.advance(2);CHECK(m.read(0xbf36)==4);
    // Polygons are list-only; reserved direct opcode 7 is invalid.
    for(auto op:{4,5,7}){
        configure(0,0,0,0,26);start(u8(op));m.advance(2);CHECK(m.read(0xbf36)==4);
    }
    // Clear only the addressed bitmap, not adjacent pages.
    m.vram[base-1]=0x42;m.vram[base+256*240]=0x43;
    configure(99,99,99,99,27);start(6);m.advance(2+256*240-1);
    CHECK(m.read(0xbf36)==1);m.advance(1);expect_done();
    CHECK(std::all_of(m.vram.begin()+base,m.vram.begin()+base+256*240,[](u8 v){return v==27;}));
    CHECK(m.vram[base-1]==0x42&&m.vram[base+256*240]==0x43);
    std::cout<<"GDC direct line/rect/fill/clear, clipping, busy/W1C/IRQ, arbitration, invalid direct op rejection: PASS\n";
}
void gdc_list_tests(){
    Machine m;m.reset();
    constexpr u32 surface=0x10000;
    auto pixel=[&](int x,int y){return m.vram[surface+y*256+x];};
    auto clear=[&](){std::fill_n(m.vram.begin()+surface,256*240,u8(0));};
    auto submit=[&](u32 addr,unsigned length){
        m.write(0xbf37,u8(addr));m.write(0xbf38,u8(addr>>8));m.write(0xbf39,u8(addr>>16));
        m.write(0xbf3a,u8(length));m.write(0xbf3b,u8(length>>8));m.write(0xbf36,25);
        CHECK(m.read(0xbf36)==1);
    };
    auto wait=[&](u8 expected=2){
        auto deadline=m.cycles+2000000;
        while(m.gdc.busy&&m.cycles<deadline)m.advance(1);
        CHECK(m.read(0xbf36)==expected);
    };
    auto load=[&](std::initializer_list<u8> bytes,u32 at=0){
        std::copy(bytes.begin(),bytes.end(),m.reu_memory.begin()+at);submit(at,bytes.size());
    };
    auto polygon=[&](std::initializer_list<std::array<int,2>> points,u8 color=99,u8 op=5){
        std::vector<u8> bytes{op,u8(points.size()),0,0,0,color,0,0,1};
        for(auto p:points){bytes.push_back(u8(p[0]));bytes.push_back(u8(p[1]));}
        bytes.push_back(255);
        std::copy(bytes.begin(),bytes.end(),m.reu_memory.begin());submit(0,bytes.size());wait();
    };
    // Same rectangle/triangle/shared-edge/concave cases as the RTL
    // tests/gdc_list_tb.v, checked against every pixel in the affected area.
    m.write(0xbf3f,1);
    load({2,2,3,4,5,77,0,0,1,5,3,0,0,0,99,0,0,1,10,10,20,10,10,20,255});
    m.advance(1+18+1+9);CHECK(!(m.pending&16)&&m.gdc.busy&&pixel(4,5)==77);
    // Changes to cfg/IRQ while busy cannot redirect a submitted list.
    m.write(0xbf37,0xff);m.write(0xbf38,0xff);m.write(0xbf39,0xff);m.write(0xbf3f,0);
    wait();CHECK(m.pending&16);m.write(0xbf88,16);
    for(int y=0;y<240;++y)for(int x=0;x<256;++x){
        u8 expected=0;
        if(x>=2&&x<=4&&y>=3&&y<=5)expected=77;
        if(x>=10&&y>=10&&x+y<30)expected=99;
        CHECK(pixel(x,y)==expected);
    }
    clear();polygon({{10,10},{20,10},{10,20}},11);
    polygon({{20,20},{20,10},{10,20}},22);
    for(int y=9;y<=21;++y)for(int x=9;x<=21;++x){
        u8 expected=x>=10&&x<20&&y>=10&&y<20?(x+y<30?11:22):0;
        CHECK(pixel(x,y)==expected);
    }
    CHECK(!(m.pending&16));
    clear();polygon({{10,230},{20,230},{20,235},{15,235},{15,245},{10,245}},33);
    for(int y=229;y<=246;++y)for(int x=9;x<=21;++x){
        u8 expected=y>=230&&y<240&&x>=10&&(x<15||(x<20&&y<235))?33:0;
        CHECK(pixel(x,y)==expected);
    }
    // Compare irregular, negative-slope, self-intersecting and 16-vertex
    // polygons with an independent exact-rational crossing oracle.
    const std::vector<std::vector<std::array<int,2>>> shapes{
        {{230,15},{250,118},{30,239},{0,71}},
        {{10,10},{100,87},{12,87},{100,10}},
        {{255,238},{0,239},{255,240}},
        {{10,20},{60,20},{20,20}},
        {{0,240},{255,240},{0,255}},
        {{0,0},{30,8},{60,0},{90,15},{120,0},{150,20},{180,0},{255,30},
         {230,200},{210,180},{180,239},{150,160},{120,239},{90,200},{60,239},{0,200}}
    };
    for(const auto& points:shapes){
        clear();
        std::vector<u8> bytes{5,u8(points.size()),0,0,0,42,0,0,1};
        for(auto p:points){bytes.push_back(u8(p[0]));bytes.push_back(u8(p[1]));}
        bytes.push_back(255);std::copy(bytes.begin(),bytes.end(),m.reu_memory.begin());
        submit(0,bytes.size());wait();
        for(int y=0;y<240;++y){
            std::array<bool,256> crossings{};
            for(unsigned n=0;n<points.size();++n){
                auto a=points[n],b=points[(n+1)%points.size()];
                if(a[1]>b[1])std::swap(a,b);
                if(y<a[1]||y>=b[1])continue;
                auto dy=b[1]-a[1];
                int intersection=(a[0]*dy+(b[0]-a[0])*(y-a[1])+dy-1)/dy;
                crossings[intersection]=!crossings[intersection];
            }
            bool inside=false;
            for(int x=0;x<256;++x){
                inside=inside!=crossings[x];CHECK(pixel(x,y)==(inside?42:0));
            }
        }
    }
    // Outline polygons close their last edge. The clipped bottom is never written.
    clear();polygon({{4,235},{10,235},{10,245},{4,245}},73,4);
    for(int y=234;y<=246;++y)for(int x=3;x<=11;++x){
        bool set=y>=235&&y<240&&x>=4&&x<=10&&(y==235||x==4||x==10);
        CHECK(pixel(x,y)==(set?73:0));
    }
    // Lists can clear then overlay a line, outline and filled rectangles,
    // crossing a REU 64 KiB boundary. No IRQ per record.
    m.vram[surface-1]=7;m.vram[surface+61440]=8;
    load({6,0,0,0,0,3,0,0,1,0,1,1,3,1,4,0,0,1,
          1,5,5,7,7,5,0,0,1,2,8,8,9,9,6,0,0,1,255},0xfff0);
    wait();CHECK(pixel(1,1)==4&&pixel(3,1)==4&&pixel(4,1)==3);
    CHECK(pixel(5,5)==5&&pixel(6,6)==3&&pixel(9,9)==6);
    CHECK(m.vram[surface-1]==7&&m.vram[surface+61440]==8);
    // Reject zero budget, invalid/nested opcodes, truncated header/vertices,
    // out-of-range base or count, and missing terminator, preserving pixels
    // of earlier completed records.
    submit(0,0);wait(4);
    load({3,255});wait(4);
    load({7,255});wait(4);
    load({2,0,0});wait(4);
    load({5,2,0,0,0,9,0,0,1,255});wait(4);
    load({4,17,0,0,0,9,0,0,1,255});wait(4);
    load({5,3,0,0,0,9,0,0,1,1,2,3,4});wait(4);
    load({0,0,0,0,0,9,0x01,0x09,3,255});wait(4);
    load({0,0,0,0,0,9,0,0,4,255});wait(4);
    load({0,3,3,3,3,8,0,0,1});wait(4);CHECK(pixel(3,3)==8);
    // An FF at the final valid REU address succeeds; an unterminated
    // record crossing out of memory fails even with budget remaining.
    load({255},Machine::reu_capacity-1);wait();
    m.reu_memory.back()=0;submit(Machine::reu_capacity-1,5);wait(4);
    submit(Machine::reu_capacity,1);wait(4);
    // List requests wait behind active REU DMA, using the actual byte
    // written by DMA. A busy GDC start sets a sticky error, not a restart.
    m.reu_memory[0x300]=0;
    m.write(0xbfc4,0);m.write(0xbfc5,3);m.write(0xbfc6,0);
    m.write(0xbfc7,8);m.write(0xbfc8,0);m.write(0xbfcb,255);m.write(0xbfc1,0x82);
    m.write(0xbf3f,1);submit(0x300,1);m.advance(8);
    CHECK(m.gdc.busy&&m.reu.busy&&m.gdc.remaining==1&&!m.gdc.fetch_latched);
    m.write(0xbf36,25);CHECK(m.read(0xbf36)==5);
    m.advance(8);CHECK(m.gdc.busy&&!m.reu.busy);
    m.advance(1);CHECK(m.gdc.fetch_latched&&m.gdc.busy);
    m.advance(1);CHECK(m.read(0xbf36)==6&&(m.pending&16));
    m.write(0xbf36,6);m.write(0xbf88,16);CHECK(m.read(0xbf36)==0&&!(m.pending&16));
    // A visible polygon scan pixel must wait for higher-priority CPU access,
    // while a non-drawing scan pixel may still advance.
    clear();load({5,3,0,0,0,50,0,0,1,1,1,6,1,1,6,255});
    auto deadline=m.cycles+10000;
    while(m.gdc.stage!=Machine::Gdc::Stage::Scan&&m.cycles<deadline)m.advance(1);
    CHECK(m.gdc.stage==Machine::Gdc::Stage::Scan&&m.gdc.x==1&&m.gdc.y==1);
    m.write(0xbff0,0);m.write(0xbff1,0);m.write(0xbff2,0);m.write(0xbff3,0x22);
    m.advance(1);CHECK(pixel(1,1)==0&&m.gdc.x==1);
    m.advance(1);CHECK(pixel(1,1)==50&&m.gdc.x==2);wait();
    std::cout<<"GDC REU lists, all record types, exact half-open polygons, budget/range/IRQ/arbitration: PASS\n";
}
void spi_tests(const std::filesystem::path& root){
    Machine m;m.mount_sd(root);m.reset();
    auto select=[&](u8 v){m.write(0xbffc,v);CHECK(m.read(0xbffc)==v);};
    auto byte=[&](u8 v=0xff){m.write(0xbffb,v);auto slow=m.read(0xbffc)&2;
        CHECK(m.read(0xbffc)&128);m.advance(slow?255:15);CHECK(m.read(0xbffc)&128);
        m.advance(1);CHECK(!(m.read(0xbffc)&128));return m.read(0xbffb);};
    auto cmd=[&](u8 command,u32 arg=0){
        CHECK(byte(0x40|command)==0xff);byte(u8(arg>>24));byte(u8(arg>>16));byte(u8(arg>>8));byte(u8(arg));byte(0x95);return byte();
    };
    select(2);CHECK(byte()==0xff);select(3);CHECK(cmd(0)==1);
    CHECK(cmd(8,0x1aa)==1);CHECK(byte()==0);CHECK(byte()==0);CHECK(byte()==1);CHECK(byte()==0xaa);
    CHECK(cmd(55)==1);select(2);select(3);CHECK(cmd(41,0x40000000)==0);
    CHECK(cmd(58)==0);CHECK(byte()==0xc0);CHECK(byte()==0xff);CHECK(byte()==0x80);CHECK(byte()==0);
    select(1);CHECK(cmd(17)==0);CHECK(byte()==0xfe);
    std::array<u8,512> boot{};for(auto& v:boot)v=byte();byte();byte();
    CHECK(boot[0]==0xeb&&boot[510]==0x55&&boot[511]==0xaa);
    CHECK(cmd(17,8192)==0x20);
    CHECK(cmd(24,8191)==0);byte(0xfe);
    for(unsigned i=0;i<512;++i)byte(u8(i^0x65));
    byte();byte();CHECK(byte()==5);CHECK(m.spi.card.sectors_written()==1);
    // An incomplete block is not committed on deselect.
    CHECK(cmd(24,8191)==0);byte(0xfe);byte(0);select(0);select(1);
    CHECK(cmd(17,8191)==0);CHECK(byte()==0xfe);
    for(unsigned i=0;i<512;++i){CHECK(byte()==u8(i^0x65));}byte();byte();
    CHECK(m.spi.card.sectors_written()==1);
    std::cout<<"SPI init, busy clocks, read/write, bounds, incomplete-block handling: PASS\n";
}
void triangle_tests(){
    std::ifstream vectors("tests/affine_triangle_vectors.hex");
    if(!vectors){vectors.clear();vectors.open("../tests/affine_triangle_vectors.hex");}
    CHECK(vectors.good());
    Machine m;m.reset();
    constexpr u32 src=0x30000,dst=0x11000;
    unsigned count=0,length,status,byte;
    while(vectors>>std::hex>>length>>status){
        for(unsigned y=0;y<4;++y)for(unsigned x=0;x<7;++x)m.vram[src+y*7+x]=x<4?u8(y*4+x):0xdd;
        std::fill_n(m.vram.begin()+dst-1,68,u8(0xa5));
        for(unsigned i=0;i<131;++i){CHECK(bool(vectors>>byte));m.reu_memory[i]=u8(byte);}
        std::array<u8,66> expected{};
        for(auto& v:expected){CHECK(bool(vectors>>byte));v=u8(byte);}
        m.write(0xbf88,16);m.write(0xbf3f,1);
        for(unsigned i=0;i<3;++i)m.write(0xbf37+i,0);
        m.write(0xbf3a,u8(length));m.write(0xbf3b,0);m.write(0xbf36,25);
        unsigned clocks=0;
        while(m.gdc.busy&&clocks<20000){
            // Interrupt reads/stores with unrelated CPU VRAM accesses.
            if(clocks%7==0)m.read(0xbff3);
            m.advance(1);++clocks;
        }
        CHECK(m.read(0xbf36)==status);
        CHECK(m.pending&16);CHECK(std::equal(expected.begin(),expected.end(),m.vram.begin()+dst));
        CHECK(m.vram[dst-1]==0xa5&&m.vram[dst+66]==0xa5);
        for(unsigned y=0;y<4;++y)for(unsigned x=0;x<7;++x)CHECK(m.vram[src+y*7+x]==(x<4?y*4+x:0xdd));
        m.write(0xbf88,16);m.advance(10);CHECK(!(m.pending&16));++count;
    }
    CHECK(count==12);
    std::cout<<"GDC textured triangle: 12 pixel/status vectors: PASS\n";
}
void affine_tests(){
    std::ifstream vectors("tests/affine_vectors.hex");
    if(!vectors){vectors.clear();vectors.open("../tests/affine_vectors.hex");}
    CHECK(vectors.good());
    Machine m;m.reset();
    constexpr u32 src=0x30000,dst=0x11000;
    unsigned count=0,length,status,byte;
    while(vectors>>std::hex>>length>>status){
        for(unsigned y=0;y<4;++y)for(unsigned x=0;x<7;++x)m.vram[src+y*7+x]=x<4?u8(y*4+x):0xdd;
        std::fill_n(m.vram.begin()+dst-1,68,u8(0xa5));
        for(unsigned i=0;i<54;++i){CHECK(bool(vectors>>byte));m.reu_memory[i]=u8(byte);}
        std::array<u8,66> expected{};
        for(auto& v:expected){CHECK(bool(vectors>>byte));v=u8(byte);}
        m.write(0xbf88,16);m.write(0xbf3f,1);
        for(unsigned i=0;i<3;++i)m.write(0xbf37+i,0);
        m.write(0xbf3a,u8(length));m.write(0xbf3b,0);m.write(0xbf36,25);
        unsigned clocks=0;
        while(m.gdc.busy&&clocks<20000){
            // Interrupt reads/stores with unrelated CPU VRAM accesses.
            if(clocks%7==0)m.read(0xbff3);
            m.advance(1);++clocks;
        }
        CHECK(m.read(0xbf36)==status);
        CHECK(m.pending&16);CHECK(std::equal(expected.begin(),expected.end(),m.vram.begin()+dst));
        CHECK(m.vram[dst-1]==0xa5&&m.vram[dst+66]==0xa5);
        for(unsigned y=0;y<4;++y)for(unsigned x=0;x<7;++x)CHECK(m.vram[src+y*7+x]==(x<4?y*4+x:0xdd));
        m.write(0xbf88,16);m.advance(10);CHECK(!(m.pending&16));++count;
    }
    CHECK(count==35);
    // Reset cancels an accepted read/store, without rolling back prior writes.
    std::fill_n(m.vram.begin()+dst,66,u8(0xa5));
    // Last vector was identity; resubmit with the terminator included.
    m.write(0xbf3a,54);m.write(0xbf36,25);
    for(unsigned i=0;i<500&&m.gdc.stage!=Machine::Gdc::Stage::AffineWrite;++i)m.advance(1);
    CHECK(m.gdc.stage==Machine::Gdc::Stage::AffineWrite);
    m.reset();m.vram[dst]=0xa5;m.advance(200);
    CHECK(!m.gdc.busy&&m.read(0xbf36)==0&&m.vram[dst]==0xa5);
    std::cout<<"GDC affine: 35 independent pixel/status vectors, CPU contention, IRQ and reset: PASS\n";
}
void scanout_tests(){
    Machine m;m.reset();
    constexpr u32 tex=0x30000,table=0x20000;
    for(unsigned i=0;i<32;++i)for(unsigned b=0;b<3;++b)m.vram[0x3fd00+3*i+b]=u8(i);
    for(unsigned y=0;y<4;++y)for(unsigned x=0;x<4;++x)m.vram[tex+y*7+x]=u8(y*4+x);
    auto row=[&](unsigned y,std::array<std::int32_t,4> q){
        for(unsigned i=0;i<4;++i)for(unsigned b=0;b<4;++b)m.vram[table+y*16+i*4+b]=u8(u32(q[i])>>(8*b));
    };
    row(4,{-16384,65536,32768,0});
    row(5,{3*65536,6*65536,-65536,0});
    std::array<u8,15> cfg{13,7,20,0,0,3,4,0,4,0,7,0,0,0,2};
    for(unsigned i=0;i<cfg.size();++i)m.write(0xbf4b+i,cfg[i]);
    m.write(0xbf4a,1);CHECK(m.read(0xbf4a)==2);
    m.write(0xbf4c,99);CHECK(m.read(0xbf4a)==6&&m.read(0xbf4c)==7);
    m.advance(Machine::line_cycles*Machine::height);CHECK(m.read(0xbf4a)==5);
    m.write(0xbf4a,4);CHECK(m.read(0xbf4a)==1);
    m.write(0xbff5,0);m.write(0xbf1b,4);m.write(0xbf1c,131);
    m.vram[2*256]=9;
    auto rgb=[](unsigned v){return 0xff000000u|v*0x010101u;};
    auto image=m.render();CHECK(image[2*256]==rgb(9));
    for(unsigned x=0;x<256;++x){
        unsigned u=((x+7)/2)&3; // floor(-.25+x*.5) modulo 4
        unsigned v=4+u;
        CHECK(image[4*256+x]==rgb(v==7?20:v));
    }
    CHECK(image[5*256]==rgb(15)&&image[5*256+1]==rgb(14));
    CHECK(image[6*256]==rgb(0)); // index zero is opaque when key is 7
    m.write(0xbf4b,31);m.write(0xbf4a,1);CHECK(m.read(0xbf4a)==5);
    CHECK(m.render()==image); // invalid commit preserves the active configuration
    m.write(0xbf4a,6);CHECK(m.read(0xbf4a)==3);
    m.advance(Machine::line_cycles*Machine::lines);
    CHECK(m.read(0xbf4a)==0&&m.render()[4*256]==rgb(20));
    std::cout<<"Affine scanout: VBlank commit, shadow lock, signed sampling, wrap/clamp, split, key and disable: PASS\n";
}
void math_tests(){
    Machine m;m.reset();
    auto w=[&](unsigned reg,u8 v){m.write(u16(0xbfb0+reg),v);};
    auto r=[&](unsigned reg){return m.read(u16(0xbfb0+reg));};
    auto word=[&](unsigned reg,u16 v){w(reg,u8(v));w(reg+1,u8(v>>8));};
    auto get=[&](unsigned reg){return u16(r(reg)|(u16(r(reg+1))<<8));};
    auto result=[&](){return u32(get(4))|(u32(get(6))<<16);};
    auto operands=[&](u16 a,u16 b,u16 angle=0){word(0,a);word(2,b);word(8,angle);};
    auto divide=[&](u8 op,u32 expected,u16 rem=0){
        auto previous=result();w(14,op);CHECK(r(14)==1&&result()==previous);
        m.advance(31);CHECK(r(14)==1&&result()==previous);
        m.advance(1);CHECK(r(14)==0&&result()==expected);
        if(op>=6)CHECK(get(10)==rem);
    };
    CHECK(r(15)==127&&r(14)==0&&result()==0&&get(10)==0&&get(12)==0);
    operands(0xffff,0xffff);w(14,0);CHECK(result()==0xfffe0001u&&r(14)==0);
    w(14,1);CHECK(result()==1);
    operands(0x8000,0x7fff);w(14,1);CHECK(result()==0xc0008000u);
    operands(0xff85,0x01c8);w(14,1);CHECK(result()==0xffff24e8u);
    operands(0x8000,0x8000);w(14,1);CHECK(result()==0x40000000u);
    for(unsigned i=0;i<256;++i){
        word(8,u16((i<<8)|0xa5));w(14,2);
        auto phase=i*std::acos(-1.0)/128;
        CHECK(get(10)==u16(std::lround(256*std::sin(phase))));
        CHECK(get(12)==u16(std::lround(256*std::cos(phase))));
        CHECK(get(8)==u16((i<<8)|0xa5)&&result()==0x40000000u);
    }
    operands(0x300,0x200);divide(3,0x180);operands(0xfd00,0x200);divide(4,0xfffffe80u);
    divide(5,128);operands(0xffff,1);divide(3,0xffff00);
    operands(0x8000,0xffff);divide(4,0x800000);
    operands(0xffff,0xffff,0xffff);divide(6,0x10001,0);
    operands(0xffff,1,0xffff);divide(6,0xffffffffu);
    operands(0x180,0x80);divide(3,0x300);
    operands(0xfe80,0x80);divide(4,0xfffffd00u);
    operands(0,0x100);divide(5,256);
    operands(0xff9c,7,0xffff);divide(7,0xfffffff2u,0xfffe);
    operands(0x64,0xfff9,0);divide(7,0xfffffff2u,2);
    operands(0xff9c,0xfff9,0xffff);divide(7,14,0xfffe);
    operands(123,10);divide(6,12,3);
    operands(0x5678,0x1234,0x1234);divide(6,0x10004,0xda8);
    operands(0xfff9,3,0xffff);divide(7,0xfffffffeu,0xffff);
    operands(7,0xfffd,0);divide(7,0xfffffffeu,1);
    operands(0xfff9,0xfffd,0xffff);divide(7,2,0xffff);
    operands(0,1,0x8000);divide(7,0x80000000u,0);
    // Wide selection changes on command, previous remainder remains visible
    // while busy, division commits atomically, and every busy write is ignored.
    operands(9,4);w(14,6);CHECK(get(10)==0);
    m.advance(5);for(unsigned reg=0;reg<16;++reg)w(reg,255);
    CHECK(get(0)==9&&get(2)==4&&get(8)==0&&r(14)==1);
    m.advance(27);CHECK(result()==2&&get(10)==1);
    w(14,2);CHECK(get(10)==0&&get(12)==256&&result()==2);
    operands(0,0xffff,0x8000);w(14,7);CHECK(r(14)==2&&result()==0&&get(10)==0);
    for(u8 op=3;op<=7;++op){operands(1,0,0xffff);w(14,op);CHECK(r(14)==2&&result()==0);}
    w(14,0xff);CHECK(r(14)==0&&result()==0);
    operands(3,2);w(14,0);for(unsigned reg:{4u,5u,6u,7u,10u,11u,12u,13u,15u})w(reg,255);
    CHECK(result()==6&&get(10)==0&&get(12)==256&&r(15)==127);
    // CPU writes start division at the instruction boundary, and elapsed
    // master clocks continue while the CPU runs at 1 MHz or stalls on DMA.
    m.write(0xbfed,1);m.cpu.pc=0x200;m.cpu.a=3;
    m.ram[0x200]=0x8d;m.ram[0x201]=0xbe;m.ram[0x202]=0xbf;
    m.ram[0x203]=m.ram[0x204]=0xea;m.step();CHECK(r(14)==1);
    m.step();CHECK(r(14)==1&&result()==6);
    m.step();CHECK(r(14)==0&&result()==384);
    operands(8,2);w(14,3);m.write(0xbfc7,16);m.write(0xbfc1,0x80);
    auto ins=m.instructions;m.step();CHECK(m.instructions==ins&&r(14)==0&&result()==1024);
    operands(3,2);w(14,3);m.reset();CHECK(r(14)==0&&result()==0&&get(0)==0&&r(15)==127);
    std::cout<<"Math MPU: all 8 commands, all 256 trig phases, signed/wide boundaries, latency, busy writes, reset and DMA independence: PASS\n";
}
static void command(Machine& m,const std::string& text,u64 settle=3000000){
    for(unsigned char ch:text+"\r"){
        CHECK(m.key(ch));m.run_until(m.cycles+10000);
    }
    m.run_until(m.cycles+settle);
}
static void command_ok(Machine& m,const std::string& text){
    command(m,text);auto screen=m.console();
    // FAT allocation scans more clusters as the committed SD seed grows.
    // Poll for the actual guest prompt instead of assuming three million
    // cycles suffices; preserve a bounded failure deadline.
    for(unsigned i=0;i<70&&screen.find(text+"\n\nOK\n")==std::string::npos;++i){
        m.run_until(m.cycles+100000);screen=m.console();
    }
    if(screen.find(text+"\n\nOK\n")==std::string::npos)
        throw std::runtime_error("BASIC command did not complete: "+text+"\n"+screen);
}
static void boot(Machine& m,const std::filesystem::path& root,const std::filesystem::path& image={}){
    m.load_rom(root);m.mount_sd(root,image);m.reset();m.run_until(1000000);
    CHECK(m.console().find("MGK BASIC")!=std::string::npos);
}
void firmware_math_tests(const std::filesystem::path& root){
    Machine m;boot(m,root);
    command_ok(m,"CHDIR \"GRAPHICS\"");command_ok(m,"LOAD \"MATHHW.BAS\"");command(m,"RUN");
    CHECK(m.console().find("MATH HW PASS 6  FAIL 0")!=std::string::npos);
    std::cout<<"Unmodified GRAPHICS/MATHHW.BAS: PASS 6 FAIL 0\n";
    command_ok(m,"LOAD \"DIVHW.BAS\"");command(m,"RUN");
    CHECK(m.console().find("DIV PASS 5  FAIL 0")!=std::string::npos);
    std::cout<<"Unmodified GRAPHICS/DIVHW.BAS: PASS 5 FAIL 0\n";
    m.cpu.p|=Cpu::I;
    auto call=[&](u16 entry){
        m.cpu.pc=0x8000;m.ram[0x8000]=0x20;m.ram[0x8001]=u8(entry);m.ram[0x8002]=u8(entry>>8);
        auto deadline=m.cycles+1000000;
        while(m.cpu.pc!=0x8003&&m.cycles<deadline&&!m.cpu.stopped)m.step();
        CHECK(m.cpu.pc==0x8003);
    };
    auto put=[&](u16 reg,u16 v){m.write(reg,u8(v));m.write(reg+1,u8(v>>8));};
    auto get=[&](u16 reg){return u16(m.read(reg)|(u16(m.read(reg+1))<<8));};
    put(0xbfb0,0xfff9);put(0xbfb2,3);put(0xbfb8,0xffff);
    m.cpu.a=7;m.cpu.x=0x12;m.cpu.y=0x34;call(0xf02a);
    CHECK(!(m.cpu.p&Cpu::C)&&m.cpu.a==0&&m.cpu.x==0x12&&m.cpu.y==0x34);
    CHECK(get(0xbfb4)==0xfffe&&get(0xbfb6)==0xffff&&get(0xbfba)==0xffff);
    m.cpu.a=192;call(0xf02d);
    CHECK(!(m.cpu.p&Cpu::C)&&m.cpu.a==0&&m.cpu.x==255&&get(0xbfbc)==0);
    put(0xbfb2,0);m.cpu.a=6;call(0xf02a);
    CHECK((m.cpu.p&Cpu::C)&&m.cpu.a==2);
    m.cpu.a=8;call(0xf02a);CHECK((m.cpu.p&Cpu::C)&&m.cpu.a==128);
    for(unsigned i=0xb0;i<=0xbf;++i)CHECK(m.unsupported_reads[i]==0&&m.unsupported_writes[i]==0);
    std::cout<<"Published KERNAL MATH_EXEC/TRIG, signed wide quotient/remainder and error handling: PASS\n";
    // CPU-side geometry KERNAL routines use the math MPU, not the separate
    // autonomous REU geometry pipeline. Execute original native programs.
    m.reset();m.run_until(1000000);command_ok(m,"CHDIR \"GRAPHICS\"");
    command(m,"BRUN \"GEOTEST.PRG\"");
    CHECK(m.console().find("BRUN \"GEOTEST.PRG\"\n1\n2\n3\n4\n5\n6\n7\n8\nP\n\nOK")!=std::string::npos);
    std::cout<<"Unmodified GRAPHICS/GEOTEST.PRG: PASS all 8 CPU-side geometry stages\n";
    command(m,"BRUN \"MATHBEN.PRG\"");
    auto report=m.console();
    CHECK(report.find("M ")!=std::string::npos&&report.find("D ")!=std::string::npos&&
          report.find("T ")!=std::string::npos&&report.find('!')==std::string::npos&&report.find("OK")!=std::string::npos);
    std::cout<<"Unmodified GRAPHICS/MATHBEN.PRG: PASS multiply/divide/trig benchmark\n";
    command(m,"BRUN \"CUBELIVE.PRG\"",9000000);
    auto frame=m.render();
    CHECK(m.mode==0&&std::count_if(frame.begin(),frame.end(),[](u32 v){return v!=0xff000000;})>1000);
    m.run_until(m.cycles+4000000);
    CHECK(m.mode==0&&m.render()!=frame);
    CHECK(m.key(27));m.run_until(m.cycles+3000000);
    CHECK(m.mode==1&&m.console().find("BRUN \"CUBELIVE.PRG\"\n\nOK")!=std::string::npos);
    std::cout<<"Unmodified GRAPHICS/CUBELIVE.PRG: PASS math-driven 3D animation and Escape exit\n";
}
void firmware_camera_tests(const std::filesystem::path& root){
    Machine m;boot(m,root);command_ok(m,"CHDIR \"GRAPHICS\"");
    command(m,"BRUN \"CAMERA.PRG\"",6000000);
    CHECK(m.mode==0&&m.flip_override&&m.active_page!=0&&m.interval==2);
    auto frame=m.render();
    auto lit=[](const auto& image){return std::count_if(image.begin(),image.end(),[](u32 v){return v!=0xff000000;});};
    CHECK(lit(frame)>1000);
    // Observe actual page flips, not the status bar's VBlank/presentation FPS.
    // The stock palette entry 160 is black: indexed output distinguishes
    // that original demo color from a missing face or interrupted raster.
    unsigned flips=0;auto page=m.active_page;
    auto end=m.cycles+16000000;
    while(m.cycles<end){
        m.run_until(m.cycles+4096);
        if(m.active_page!=page){
            page=m.active_page;++flips;
            auto begin=m.vram.begin()+u32(page)*65536;
            CHECK(page==1||page==2);
            CHECK(std::count_if(begin,begin+61440,[](u8 p){return p!=0;})>1000);
        }
    }
    CHECK(flips>=40&&m.mode==0&&m.render()!=frame);
    std::cout<<"CAMERA.PRG scheduled presentations over two virtual seconds: "<<flips<<" ("<<flips/2.0<<" scene FPS)\n";
    // Pause camera rotation (frames still present), then zoom toward cube
    // while paused. Test actual keyboard controls, not only a framebuffer.
    CHECK(m.key('0'));m.run_until(m.cycles+1000000);
    auto paused=m.render();m.run_until(m.cycles+1000000);
    CHECK(m.render()==paused&&m.active_page!=0);
    CHECK(m.key('Z'));m.run_until(m.cycles+1000000);
    auto zoomed=m.render();CHECK(zoomed!=paused&&lit(zoomed)>lit(paused));
    CHECK(m.key('R'));m.run_until(m.cycles+1000000);
    CHECK(m.render()!=zoomed&&m.active_page!=0);
    CHECK(m.key(27));m.run_until(m.cycles+3000000);
    CHECK(m.mode==1&&!m.flip_override&&!m.geometry.busy()&&m.interval==1);
    CHECK(m.console().find("BRUN \"CAMERA.PRG\"\n\nOK")!=std::string::npos);
    CHECK(m.unsupported_writes[0xcf]==0);
    std::cout<<"Unmodified GRAPHICS/CAMERA.PRG: PASS automatic scene render, scheduled flip, pause/zoom/reset and Escape exit\n";
}
void firmware_bitmap_tests(const std::filesystem::path& root){
    Machine m;boot(m,root);
    // Verify real firmware mode switch and direct PLOT before invoking LINE.
    command_ok(m,"MODE 0:PLOT 50,60,15");
    CHECK(m.mode==0&&m.base(0)==0x10000);
    CHECK(m.vram[0x10000+60*256+50]==15&&m.render()[60*256+50]==0xffffffff);
    command_ok(m,"LINE 10,10,30,30,15");
    CHECK(m.read(0xbf36)==2&&m.render()[10*256+10]==0xffffffff&&
          m.render()[20*256+20]==0xffffffff&&m.render()[30*256+30]==0xffffffff);
    command_ok(m,"MODE 1");CHECK(m.mode==1);
    std::cout<<"Published firmware MODE 0 PLOT/LINE pixels and return to text: PASS\n";

    // Exercise the real preloaded graphics demo from its own directory,
    // rather than merely testing the MMIO engine with synthetic registers.
    m.reset();m.run_until(1000000);
    command_ok(m,"CHDIR \"GRAPHICS\"");command_ok(m,"LOAD \"GDC.BAS\"");
    command(m,"RUN",25000000);CHECK(m.mode==0);
    auto image=m.render();
    auto lit=std::count_if(image.begin(),image.end(),[](u32 v){return v!=0xff000000;});
    CHECK(lit>10000&&m.unsupported_reads[0x36]==0&&m.unsupported_writes[0x36]==0);
    CHECK(m.key('X'));m.run_until(m.cycles+3000000);
    CHECK(m.mode==1&&m.console().find("OK")!=std::string::npos);
    std::cout<<"Unmodified GRAPHICS/GDC.BAS radial-line render and key exit: PASS ("<<lit<<" nonblack pixels)\n";
}
void firmware_affine_basic_tests(const std::filesystem::path& root){
    Machine m;boot(m,root);
    command_ok(m,"CHDIR \"TESTS\"");
    command_ok(m,"LOAD \"AFFINE.BAS\"");command(m,"RUN");
    CHECK(m.console().find("AFFINE PASS 8  FAIL 0")!=std::string::npos);
    // Tokenizer and LIST round trip through actual firmware, not host tokenization.
    command_ok(m,"NEW");
    command(m,"10 AFFSRC 196608,2,2,2");
    command(m,"20 AFFMAT -32768,32767,-.25,.25,0,1");
    command(m,"30 AFFBLIT 8192,0,0,1,1,0,0");
    command(m,"LIST");
    auto listing=m.console();
    CHECK(listing.find("10 AFFSRC 196608,2,2,2")!=std::string::npos);
    CHECK(listing.find("20 AFFMAT -32768,32767,-.25,.25\n,0,1")!=std::string::npos);
    CHECK(listing.find("30 AFFBLIT 8192,0,0,1,1,0,0")!=std::string::npos);
    m.reu_memory[8191]=0x56;m.reu_memory[8246]=0x78;
    command_ok(m,"RUN");
    const std::array<u32,6> coeff{0x80000000u,0x7fff0000u,0xffffc000u,0x4000u,0,0x10000u};
    for(unsigned i=0;i<coeff.size();++i)
        for(unsigned j=0;j<4;++j)CHECK(m.reu_memory[8192+29+i*4+j]==u8(coeff[i]>>(8*j)));
    CHECK(m.reu_memory[8191]==0x56&&m.reu_memory[8245]==0xff&&m.reu_memory[8246]==0x78);
    auto reject=[&](const std::string& statement){
        command(m,"CLS");command(m,statement);
        CHECK(m.console().find("?FC ERROR")!=std::string::npos);
    };
    reject("AFFMAT 32768,0,1,0,0,1");
    reject("AFFBLIT 262120,0,0,1,1,0,0");
    command_ok(m,"AFFSRC 196608,2,2,1");
    reject("AFFBLIT 8192,0,0,1,1,0,0");
    std::cout<<"BASIC affine: 8 pixel assertions, typed tokens/LIST, Q16.16 limits, scratch bounds and invalid arguments: PASS\n";
}
void firmware_gdc_list_tests(const std::filesystem::path& root){
    Machine m;boot(m,root);
    command_ok(m,"CHDIR \"TESTS\"");command_ok(m,"LOAD \"LIST.BAS\"");command(m,"RUN",5000000);
    auto console=m.console();
    if(console.find("LIST PASS 5  FAIL 0")==std::string::npos)
        throw std::runtime_error("LIST.BAS regression did not pass:\n"+console);
    std::cout<<"Unmodified TESTS/LIST.BAS: PASS 5  FAIL 0\n";
    // Test the published fixed-ROM GDC API, not just direct MMIO.
    std::array<u8,10> records{0,2,3,4,3,91,0,0,2,255};
    std::copy(records.begin(),records.end(),m.reu_memory.begin()+0x1000);
    std::array<u8,9> descriptor{0,0x10,0,u8(records.size()),0,0,0,0,0};
    std::copy(descriptor.begin(),descriptor.end(),m.ram.begin()+0x8100);
    auto call=[&](u16 entry){
        m.cpu.pc=0x8000;m.ram[0x8000]=0x20;m.ram[0x8001]=u8(entry);m.ram[0x8002]=u8(entry>>8);
        auto deadline=m.cycles+1000000;
        while(m.cpu.pc!=0x8003&&m.cycles<deadline&&!m.cpu.stopped)m.step();
        CHECK(m.cpu.pc==0x8003);
    };
    m.cpu.p|=Cpu::I;auto zp6=m.ram[6],zp7=m.ram[7];
    m.cpu.a=3;m.cpu.x=0;m.cpu.y=0x81;call(0xf027);
    CHECK(!(m.cpu.p&Cpu::C)&&m.ram[6]==zp6&&m.ram[7]==zp7);
    call(0xf021);CHECK(m.cpu.a==2&&!(m.cpu.p&Cpu::C));
    call(0xf024);CHECK(m.cpu.a==2&&m.vram[0x20000+3*256+2]==91&&m.vram[0x20000+3*256+4]==91);
    std::cout<<"Published KERNAL GDC SUBMIT/WAIT/STATUS list: PASS\n";
    m.reset();m.run_until(1000000);
    command_ok(m,"CHDIR \"GRAPHICS\"");command_ok(m,"LOAD \"GDCLIST.BAS\"");command(m,"RUN",3000000);
    CHECK(m.mode==0&&m.read(0xbf36)==2&&m.unsupported_writes[0x36]==0);
    CHECK(m.vram[0x10000+20*256+20]==40&&m.vram[0x10000+100*256+128]==200);
    CHECK(m.vram[0x10000+219*256+235]==40&&m.vram[0x10000+200*256+128]==40);
    CHECK(m.vram[0x10000+30*256+128]==40);
    auto pixels=m.render();
    CHECK(std::count_if(pixels.begin(),pixels.end(),[](u32 c){return c!=0xff000000;})>40000);
    CHECK(m.key('X'));m.run_until(m.cycles+3000000);
    CHECK(m.mode==1&&m.console().find("OK")!=std::string::npos);
    std::cout<<"Unmodified GRAPHICS/GDCLIST.BAS rectangle/triangle render and key exit: PASS\n";
}
void firmware_sprite_tests(const std::filesystem::path& root){
    Machine m;boot(m,root);
    command_ok(m,"CHDIR \"GRAPHICS\"");command_ok(m,"LOAD \"SPACE.BAS\"");
    command(m,"RUN",2500000);
    constexpr auto desc=0x3f900;
    std::array<u8,4> x{};
    std::array<u8,4> image{};
    for(unsigned n=0;n<4;++n){
        const auto d=desc+16*n;
        CHECK(m.vram[d+5]&1);CHECK(m.vram[d+1]==40+n*40);
        CHECK(m.vram[d]>0&&m.vram[d]<240&&m.vram[d+3]==0x60);
        x[n]=m.vram[d];image[n]=m.vram[d+2];
    }
    m.run_until(m.cycles+8*Machine::line_cycles*Machine::lines);
    for(unsigned n=0;n<4;++n){
        const auto d=desc+16*n;
        CHECK(m.vram[d]>x[n]&&m.vram[d+2]!=image[n]);
    }
    m.run_until(m.cycles+180*Machine::line_cycles*Machine::lines);
    auto frame=m.render();
    for(unsigned i=0;i<16;++i){CHECK(m.vram[0x6000+i]==255-i*8);}
    auto flags=[&](unsigned n,u8 value){
        u32 at=desc+16*n+5;m.write(0xbff0,u8(at));m.write(0xbff1,u8(at>>8));
        m.write(0xbff2,u8(at>>16));m.write(0xbff3,value);
    };
    auto ptr=m.pointer;auto increment=m.increment;
    for(unsigned n=0;n<4;++n)flags(n,0);
    auto background=m.render();
    for(unsigned n=0;n<4;++n){
        const auto d=desc+16*n;
        CHECK(m.vram[d]==240&&m.vram[d+2]<=8);
        for(unsigned y=0;y<8;++y)for(unsigned x=0;x<8;++x){
            auto pos=(40+n*40+y)*256+240+x;
            bool set=m.vram[0x6000+m.vram[d+2]+y]&(128>>x);
            CHECK(frame[pos]==(set?0xffffffff:background[pos]));
        }
        flags(n,1);
    }
    m.write(0xbff0,u8(ptr));m.write(0xbff1,u8(ptr>>8));m.write(0xbff2,u8(ptr>>16));
    m.write(0xbff4,increment);
    CHECK(m.key('X'));m.run_until(m.cycles+3000000);
    for(unsigned n=0;n<4;++n)CHECK(!(m.vram[desc+16*n+5]&1));
    CHECK(m.console().find("OK")!=std::string::npos);
    std::cout<<"Unmodified GRAPHICS/SPACE.BAS movement, animation, pixel render and key exit: PASS\n";
}
void firmware_reu_tests(const std::filesystem::path& root){
    Machine m;boot(m,root);
    command_ok(m,"CHDIR \"TESTS\"");command_ok(m,"LOAD \"REU.BAS\"");command(m,"RUN",5000000);
    auto console=m.console();
    if(console.find("PASS 10  FAIL 0")==std::string::npos)
        throw std::runtime_error("REU.BAS regression did not pass:\n"+console);
    CHECK(m.unsupported_reads[0xc0]==0&&m.unsupported_writes[0xc1]==0);
    std::cout<<"Unmodified TESTS/REU.BAS: PASS 10  FAIL 0\n";
    // Call the published KERNAL stubs via a real guest JSR and check
    // descriptor contents, return status/carry, and zero-page preservation.
    auto call=[&](u16 entry){
        m.cpu.pc=0x8000;m.ram[0x8000]=0x20;m.ram[0x8001]=u8(entry);m.ram[0x8002]=u8(entry>>8);
        auto deadline=m.cycles+1000000;
        while(m.cpu.pc!=0x8003&&m.cycles<deadline&&!m.cpu.stopped)m.step();
        CHECK(m.cpu.pc==0x8003);
    };
    m.cpu.p|=Cpu::I;
    std::array<u8,10> desc{0xfe,0xff,2,0xfe,0xff,1,4,0,0,0};
    for(unsigned i=0;i<4;++i)m.vram[0x2fffe + i]=u8(0xe0+i);
    std::copy(desc.begin(),desc.end(),m.ram.begin()+0x8100);
    auto zp6=m.ram[6],zp7=m.ram[7];m.cpu.a=3;m.cpu.x=0;m.cpu.y=0x81;
    call(0xf012);CHECK(!(m.cpu.p&Cpu::C)&&m.ram[6]==zp6&&m.ram[7]==zp7);
    call(0xf018);CHECK(m.cpu.a==2&&!(m.cpu.p&Cpu::C));
    for(unsigned i=0;i<4;++i){CHECK(m.reu_memory[0x1fffe + i]==0xe0+i);}
    desc[0]=0;desc[1]=0;desc[2]=3;std::copy(desc.begin(),desc.end(),m.ram.begin()+0x8100);
    m.cpu.a=4;m.cpu.x=0;m.cpu.y=0x81;call(0xf012);call(0xf018);
    CHECK(m.cpu.a==2&&!(m.cpu.p&Cpu::C));
    for(unsigned i=0;i<4;++i){CHECK(m.vram[0x30000+i]==0xe0+i);}
    call(0xf015);CHECK(m.cpu.a==2);call(0xf01b);CHECK(m.cpu.a==18);
    std::cout<<"Published KERNAL DMA START/WAIT/STATUS/SIZE, VRAM round trip: PASS\n";
}
void firmware_dma_slideshow_tests(const std::filesystem::path& root){
    Machine m;boot(m,root);
    command_ok(m,"CHDIR \"GRAPHICS\"");command_ok(m,"LOAD \"DMASHOW.BAS\"");
    std::array<u8,768> palette{};
    std::copy_n(m.vram.begin()+0x3fd00,palette.size(),palette.begin());
    command(m,"RUN",0);
    unsigned seen=0;auto deadline=m.cycles+250000000;
    while(seen!=15&&m.cycles<deadline&&!m.cpu.stopped){
        m.run_until(m.cycles+50000);
        if(!m.reu.busy||m.reu.op!=4)continue;
        auto slot=m.reu.offset_cfg/65536;
        CHECK(slot<4&&m.reu.offset_cfg==slot*65536&&m.reu.host_cfg==0&&m.reu.video_hi==1);
        while(m.reu.busy&&m.cycles<deadline)m.step();
        CHECK(m.mode==0&&m.read(0xbfc0)==2);
        auto begin=m.reu_memory.begin()+slot*65536;
        CHECK(std::equal(begin,begin+61440,m.vram.begin()+65536));
        CHECK(std::count_if(begin,begin+61440,[](u8 v){return v!=0;})>40000);
        seen|=1u<<slot;
    }
    CHECK(seen==15);
    for(unsigned f=1;f<4;++f){
        auto a=m.reu_memory.begin()+(f-1)*65536,b=m.reu_memory.begin()+f*65536;
        CHECK(!std::equal(a,a+61440,b));
    }
    auto frame=m.render();
    CHECK(std::count_if(frame.begin(),frame.end(),[](u32 v){return v!=0xff000000;})>40000);
    auto playback_cycles=m.cycles;
    CHECK(m.key('X'));m.run_until(m.cycles+15000000);
    CHECK(m.mode==1&&m.console().find("OK")!=std::string::npos);
    CHECK(std::equal(palette.begin(),palette.end(),m.vram.begin()+0x3fd00));
    std::cout<<"Unmodified GRAPHICS/DMASHOW.BAS four REU pages, playback, key exit, palette restore: PASS ("<<playback_cycles<<" cycles)\n";
}
void firmware_disk_tests(const std::filesystem::path& root){
    Machine m;boot(m,root);
    command(m,"CATALOG");CHECK(m.console().find("TESTS   .   /")!=std::string::npos);
    CHECK(m.console().find("GRAPHICS.   /")!=std::string::npos);
    command_ok(m,"CHDIR \"TESTS\"");command_ok(m,"LOAD \"ALL.BAS\"");command(m,"RUN");
    auto screen=m.console();CHECK(screen.find("PASS 17  FAIL 0")!=std::string::npos);
    std::cout<<"Unmodified TESTS/ALL.BAS: PASS 17  FAIL 0\n";
    m.reset();m.run_until(1000000);
    command_ok(m,"CHDIR \"GRAPHICS\"");auto reads=m.spi.card.sectors_read();
    command_ok(m,"BLOAD \"CAMERA.PRG\"");CHECK(m.spi.card.sectors_read()>reads);
    std::cout<<"GRAPHICS directory and CAMERA.PRG BLOAD: PASS (disk-only check)\n";
    // A unique scratch card guarantees that the user's real persistent image
    // is never opened, changed or removed by these tests.
    auto tmp=std::filesystem::temp_directory_path()/("mgk-sd-test-"+std::to_string(std::chrono::steady_clock::now().time_since_epoch().count()));
    CHECK(std::filesystem::create_directory(tmp));
    struct Cleanup {std::filesystem::path dir;~Cleanup(){std::error_code ec;std::filesystem::remove_all(dir,ec);}} cleanup{tmp};
    auto image=tmp/"test.img";
    {
        Machine writer;boot(writer,root,image);
        // FAT allocator scans every occupied cluster; the extra seeded BASIC
        // regression grows the scan. Keep the success check, allow 6M cycles.
        command_ok(writer,"MKDIR \"NATIVE\"");command_ok(writer,"CHDIR \"NATIVE\"");
        command(writer,"10 PRINT \"PERSISTENCE OK\"");command_ok(writer,"SAVE \"CHECK.BAS\"");
        CHECK(writer.spi.card.sectors_written()>0);writer.spi.card.flush();
    }
    {
        Machine reader;boot(reader,root,image);
        command_ok(reader,"CHDIR \"NATIVE\"");command_ok(reader,"LOAD \"CHECK.BAS\"");command(reader,"RUN");
        CHECK(reader.console().find("RUN\nPERSISTENCE OK\n")!=std::string::npos);
        command_ok(reader,"DELETE \"CHECK.BAS\"");command_ok(reader,"CHDIR \"..\"");command_ok(reader,"RMDIR \"NATIVE\"");
        reader.spi.card.flush();
    }
    {
        Machine reader;boot(reader,root,image);command(reader,"CATALOG");
        CHECK(reader.console().find("NATIVE  .   /")==std::string::npos);
    }
    CHECK(std::filesystem::file_size(image)==SdCard::image_size);
    {
        std::vector<u8> rtl_storage(SdCard::image_size);
        RtlSdBacking rtl(rtl_storage);rtl.open(image);
        CHECK(rtl_storage[0]==0xeb&&rtl_storage[510]==0x55);
        bool locked=false;try{Machine contender;contender.mount_sd(root,image);}catch(const std::exception& e){locked=std::string(e.what()).find("in use")!=std::string::npos;}
        CHECK(locked);rtl_storage.back()=0x65;rtl.flush();
    }
    {
        Machine m;boot(m,root,image);
        // Native adapter must also reject this card while the emulator holds it.
        std::vector<u8> rtl_storage(SdCard::image_size);
        bool locked=false;try{RtlSdBacking rtl(rtl_storage);rtl.open(image);}catch(const std::exception& e){locked=std::string(e.what()).find("in use")!=std::string::npos;}
        CHECK(locked);
        auto& card=m.spi.card;card.select(true);
        auto cmd=[&](u8 c,u32 a=0){card.exchange(0x40|c);card.exchange(u8(a>>24));card.exchange(u8(a>>16));card.exchange(u8(a>>8));card.exchange(u8(a));card.exchange(0xff);return card.exchange(0xff);};
        CHECK(cmd(0)==1);CHECK(cmd(55)==1);CHECK(cmd(41)==0);
        CHECK(cmd(17,8191)==0);CHECK(card.exchange(255)==0xfe);
        u8 last=0;for(unsigned i=0;i<512;++i)last=card.exchange(255);
        CHECK(last==0x65);
    }
    std::cout<<"Shared image adapter: emulator/RTL-byte-array round trip and exclusive writer lock: PASS\n";
    // Reject a malformed existing image rather than overwrite it.
    auto bad=tmp/"bad.img";{std::ofstream out(bad);out<<"bad";}
    bool rejected=false;try{Machine invalid;invalid.mount_sd(root,bad);}catch(const std::exception&){rejected=true;}
    CHECK(rejected&&std::filesystem::file_size(bad)==3);
    std::cout<<"BASIC MKDIR/CHDIR/SAVE/LOAD/RUN/DELETE/RMDIR and cross-session persistence: PASS\n";
}
int main(int argc,char** argv){
    try{
        status_tests();
        cpu_tests();std::cout<<"CPU smoke: PASS\n";
        machine_tests();std::cout<<"Machine/MMIO/render smoke: PASS\n";
        blitter_tests();sprite_tests();reu_tests();geometry_tests();gdc_tests();gdc_list_tests();affine_tests();triangle_tests();scanout_tests();math_tests();
        if(argc>1){
            Machine m;m.load_rom(argv[1]);m.reset();m.run_until(1000000);
            auto screen=m.console();CHECK(screen.find("MGK BASIC")!=std::string::npos);CHECK(screen.find("OK")!=std::string::npos);
            for(char ch:std::string("PRINT 2+2\r")){CHECK(m.key(ch));m.run_until(m.cycles+10000);}
            m.run_until(2000000);screen=m.console();CHECK(screen.find("PRINT 2+2\n 4\n")!=std::string::npos);
            for(char ch:std::string("FOR I=1 TO 3:PRINT I:NEXT\r")){CHECK(m.key(ch));m.run_until(m.cycles+10000);}
            m.run_until(3000000);screen=m.console();CHECK(screen.find(" 1\n 2\n 3\n")!=std::string::npos);
            std::cout<<"Published firmware BASIC boot, arithmetic and FOR/NEXT: PASS\n";
            firmware_math_tests(argv[1]);firmware_camera_tests(argv[1]);firmware_bitmap_tests(argv[1]);firmware_gdc_list_tests(argv[1]);firmware_affine_basic_tests(argv[1]);firmware_sprite_tests(argv[1]);firmware_reu_tests(argv[1]);firmware_dma_slideshow_tests(argv[1]);spi_tests(argv[1]);firmware_disk_tests(argv[1]);
        }
        return 0;
    }catch(const std::exception& e){std::cerr<<"FAIL: "<<e.what()<<'\n';return 1;}
}
