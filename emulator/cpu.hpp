#pragma once
#include <cstdint>

namespace mgk {
using u8 = std::uint8_t;
using u16 = std::uint16_t;
using u32 = std::uint32_t;
using u64 = std::uint64_t;

struct Bus {
    virtual u8 read(u16 address) = 0;
    virtual void write(u16 address, u8 value) = 0;
    virtual ~Bus() = default;
};

// Instruction-level CMOS 6502. Bus transactions are ordered, but dummy
// accesses and sub-instruction timing are deliberately not modeled.
struct Cpu {
    enum Flag : u8 { C=1, Z=2, I=4, D=8, B=16, U=32, V=64, N=128 };
    Bus& bus;
    u16 pc=0;
    u8 a=0,x=0,y=0,s=0xfd,p=U|I;
    bool waiting=false, stopped=false;
    explicit Cpu(Bus& b):bus(b){}
    void reset();
    unsigned step(bool irq=false, bool nmi=false);
private:
    u8 fetch();
    u16 word();
    u16 zpword(u8 address);
    u16 readword(u16 address);
    void push(u8 v);
    u8 pop();
    void flag(Flag f,bool v);
    void nz(u8 v);
    void adc(u8 value);
    void sbc(u8 value);
    void compare(u8 reg,u8 value);
    unsigned branch(bool take);
    unsigned interrupt(u16 vector,bool software);
};
}
