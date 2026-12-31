#include "machine.hpp"
#include <iostream>
#include <stdexcept>

using namespace mgk;
#define CHECK(c) do { if(!(c))throw std::runtime_error("line "+std::to_string(__LINE__)+": " #c); } while(false)

struct Flat : Bus {
    std::array<u8,65536> mem{};
    u8 read(u16 a) override{return mem[a];}
    void write(u16 a,u8 v)override{mem[a]=v;}
};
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
int main(int argc,char** argv){
    try{
        cpu_tests();std::cout<<"CPU smoke: PASS\n";
        machine_tests();std::cout<<"Machine/MMIO/render smoke: PASS\n";
        if(argc>1){
            Machine m;m.load_rom(argv[1]);m.reset();m.run_until(1000000);
            auto screen=m.console();CHECK(screen.find("MGK BASIC")!=std::string::npos);CHECK(screen.find("OK")!=std::string::npos);
            for(char ch:std::string("PRINT 2+2\r")){CHECK(m.key(ch));m.run_until(m.cycles+10000);}
            m.run_until(2000000);screen=m.console();CHECK(screen.find("PRINT 2+2\n 4\n")!=std::string::npos);
            for(char ch:std::string("FOR I=1 TO 3:PRINT I:NEXT\r")){CHECK(m.key(ch));m.run_until(m.cycles+10000);}
            m.run_until(3000000);screen=m.console();CHECK(screen.find(" 1\n 2\n 3\n")!=std::string::npos);
            std::cout<<"Published firmware BASIC boot, arithmetic and FOR/NEXT: PASS\n";
        }
        return 0;
    }catch(const std::exception& e){std::cerr<<"FAIL: "<<e.what()<<'\n';return 1;}
}
