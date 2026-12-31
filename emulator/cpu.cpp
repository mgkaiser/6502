#include "cpu.hpp"
#include <stdexcept>
#include <string>

namespace mgk {
u8 Cpu::fetch(){return bus.read(pc++);}
u16 Cpu::word(){auto lo=fetch();return u16(lo|(fetch()<<8));}
u16 Cpu::zpword(u8 at){auto lo=bus.read(at);return u16(lo|(bus.read(u8(at+1))<<8));}
u16 Cpu::readword(u16 at){auto lo=bus.read(at);return u16(lo|(bus.read(u16(at+1))<<8));}
void Cpu::push(u8 v){bus.write(0x100|s,v);--s;}
u8 Cpu::pop(){return bus.read(0x100|++s);}
void Cpu::flag(Flag f,bool v){p=u8(v?p|f:p&~f);}
void Cpu::nz(u8 v){flag(Z,v==0);flag(N,v&0x80);}
void Cpu::reset(){a=x=y=0;s=0xfd;p=U|I;waiting=stopped=false;pc=readword(0xfffc);}
unsigned Cpu::interrupt(u16 vector,bool software){
    push(u8(pc>>8));push(u8(pc));push(u8((p|U)|(software?B:0)));
    flag(I,true);flag(D,false);pc=readword(vector);return 7;
}
void Cpu::compare(u8 reg,u8 value){flag(C,reg>=value);nz(u8(reg-value));}
void Cpu::adc(u8 v){
    unsigned carry=p&C?1:0; unsigned sum=a+v+carry;
    if(p&D){
        unsigned lo=(a&15)+(v&15)+carry;
        if(lo>9)lo+=6;
        unsigned hi=(a&0xf0)+(v&0xf0)+(lo>15?16:0);
        flag(V,(~(a^v)&(a^hi)&0x80)!=0);
        if(hi>0x90)hi+=0x60;
        flag(C,hi>255);a=u8((hi&0xf0)|(lo&15));
    }else{flag(V,(~(a^v)&(a^sum)&0x80)!=0);flag(C,sum>255);a=u8(sum);}
    nz(a);
}
void Cpu::sbc(u8 v){
    int borrow=p&C?0:1;int diff=int(a)-v-borrow;
    flag(V,((a^v)&(a^diff)&0x80)!=0);flag(C,diff>=0);
    if(p&D){
        int lo=int(a&15)-(v&15)-borrow;
        int hi=int(a>>4)-(v>>4);
        if(lo<0){lo-=6;--hi;}if(hi<0)hi-=6;
        a=u8((hi*16)|(lo&15));
    }else a=u8(diff);
    nz(a);
}
static bool crossed(u16 a,u16 b){return ((a^b)&0xff00)!=0;}
unsigned Cpu::branch(bool take){
    auto d=static_cast<std::int8_t>(fetch());if(!take)return 2;
    auto old=pc;pc=u16(pc+d);return 3+crossed(old,pc);
}
unsigned Cpu::step(bool irq,bool nmi){
    if(stopped)return 1;
    if(nmi||irq)waiting=false;
    if(nmi)return interrupt(0xfffa,false);
    if(irq&&!(p&I))return interrupt(0xfffe,false);
    if(waiting)return 1;
    u8 op=fetch();
    // ORA AND EOR ADC STA LDA CMP SBC: regular group plus CMOS (zp).
    if((op&3)==1 || (op&0x1f)==0x12){
        unsigned kind=op>>5,mode=(op>>2)&7,cycles=0;u16 addr=0,base=0;
        bool store=kind==4,imm=false;
        if((op&0x1f)==0x12){addr=zpword(fetch());cycles=5;}
        else switch(mode){
        case 0:addr=zpword(u8(fetch()+x));cycles=6;break;
        case 1:addr=fetch();cycles=3;break;
        case 2:
            if(!store){imm=true;cycles=2;}
            break;
        case 3:addr=word();cycles=4;break;
        case 4:base=zpword(fetch());addr=u16(base+y);cycles=store?6:5+crossed(base,addr);break;
        case 5:addr=u8(fetch()+x);cycles=4;break;
        case 6:base=word();addr=u16(base+y);cycles=store?5:4+crossed(base,addr);break;
        case 7:base=word();addr=u16(base+x);cycles=store?5:4+crossed(base,addr);break;
        }
        // $89 is BIT immediate, not a store.
        if(op==0x89){flag(Z,(a&fetch())==0);return 2;}
        if(store){bus.write(addr,a);return cycles;}
        auto v=imm?fetch():bus.read(addr);
        switch(kind){
        case 0:a|=v;nz(a);break;case 1:a&=v;nz(a);break;
        case 2:a^=v;nz(a);break;case 3:adc(v);cycles+=bool(p&D);break;
        case 5:a=v;nz(a);break;case 6:compare(a,v);break;
        case 7:sbc(v);cycles+=bool(p&D);break;
        }
        return cycles;
    }
    // Memory/accumulator shifts and INC/DEC.
    unsigned kind=op>>5,low=op&0x1f;
    if((kind<4 || kind>=6) && (low==6||low==0x0e||low==0x16||low==0x1e||(low==0x0a&&kind<4))){
        bool acc=low==0x0a;u16 at=0;unsigned cycles=2;
        if(!acc){switch(low){
            case 6:at=fetch();cycles=5;break;case 0x0e:at=word();cycles=6;break;
            case 0x16:at=u8(fetch()+x);cycles=6;break;
            case 0x1e:at=u16(word()+x);cycles=kind>=6?7:6;break;
        }}
        auto v=acc?a:bus.read(at);bool carry=p&C;
        switch(kind){
        case 0:flag(C,v&128);v=u8(v<<1);break;
        case 1:flag(C,v&128);v=u8((v<<1)|carry);break;
        case 2:flag(C,v&1);v>>=1;break;
        case 3:flag(C,v&1);v=u8((v>>1)|(carry?128:0));break;
        case 6:--v;break;case 7:++v;break;
        }
        nz(v);if(acc)a=v;else bus.write(at,v);return cycles;
    }
    // Rockwell bit instructions (not yet qualified against the MGK RTL).
    if((op&15)==7){auto at=fetch();auto v=bus.read(at);auto bit=u8(1u<<((op>>4)&7));bus.write(at,op&128?v|bit:v&~bit);return 5;}
    if((op&15)==15){auto v=bus.read(fetch());bool set=v&(1u<<((op>>4)&7));return branch(set==bool(op&128))+3;}
    u16 at=0,base=0;u8 v=0;
    switch(op){
    case 0x00:fetch();return interrupt(0xfffe,true);
    case 0x04:case 0x0c:case 0x14:case 0x1c:
        at=(op&8)?word():fetch();v=bus.read(at);flag(Z,(v&a)==0);
        bus.write(at,op&16?v&~a:v|a);return op&8?6:5;
    case 0x08:push(p|B|U);return 3;
    case 0x10:return branch(!(p&N));case 0x30:return branch(p&N);
    case 0x50:return branch(!(p&V));case 0x70:return branch(p&V);
    case 0x90:return branch(!(p&C));case 0xb0:return branch(p&C);
    case 0xd0:return branch(!(p&Z));case 0xf0:return branch(p&Z);
    case 0x80:return branch(true);
    case 0x18:flag(C,false);return 2;case 0x38:flag(C,true);return 2;
    case 0x58:flag(I,false);return 2;case 0x78:flag(I,true);return 2;
    case 0xb8:flag(V,false);return 2;case 0xd8:flag(D,false);return 2;case 0xf8:flag(D,true);return 2;
    case 0x1a:++a;nz(a);return 2;case 0x3a:--a;nz(a);return 2;
    case 0x20:at=word();base=u16(pc-1);push(u8(base>>8));push(u8(base));pc=at;return 6;
    case 0x24:case 0x2c:case 0x34:case 0x3c:
        switch(op){case 0x24:at=fetch();break;case 0x2c:at=word();break;case 0x34:at=u8(fetch()+x);break;default:base=word();at=u16(base+x);break;}
        v=bus.read(at);flag(Z,(a&v)==0);flag(N,v&128);flag(V,v&64);
        return op==0x24?3:op==0x3c?4+crossed(base,at):4;
    case 0x28:p=u8((pop()&~B)|U);return 4;
    case 0x40:p=u8((pop()&~B)|U);v=pop();pc=u16(v|(pop()<<8));return 6;
    case 0x48:push(a);return 3;case 0x68:a=pop();nz(a);return 4;
    case 0x5a:push(y);return 3;case 0x7a:y=pop();nz(y);return 4;
    case 0xda:push(x);return 3;case 0xfa:x=pop();nz(x);return 4;
    case 0x4c:pc=word();return 3;case 0x6c:pc=readword(word());return 6;
    case 0x7c:pc=readword(u16(word()+x));return 6;
    case 0x60:v=pop();pc=u16((v|(pop()<<8))+1);return 6;
    case 0x64:bus.write(fetch(),0);return 3;case 0x74:bus.write(u8(fetch()+x),0);return 4;
    case 0x9c:bus.write(word(),0);return 4;case 0x9e:bus.write(u16(word()+x),0);return 5;
    case 0x84:bus.write(fetch(),y);return 3;case 0x8c:bus.write(word(),y);return 4;
    case 0x94:bus.write(u8(fetch()+x),y);return 4;
    case 0x86:bus.write(fetch(),x);return 3;case 0x8e:bus.write(word(),x);return 4;
    case 0x96:bus.write(u8(fetch()+y),x);return 4;
    case 0x88:--y;nz(y);return 2;case 0xc8:++y;nz(y);return 2;
    case 0xca:--x;nz(x);return 2;case 0xe8:++x;nz(x);return 2;
    case 0x8a:a=x;nz(a);return 2;case 0x98:a=y;nz(a);return 2;
    case 0x9a:s=x;return 2;case 0xa8:y=a;nz(y);return 2;
    case 0xaa:x=a;nz(x);return 2;case 0xba:x=s;nz(x);return 2;
    case 0xa0:y=fetch();nz(y);return 2;case 0xa2:x=fetch();nz(x);return 2;
    case 0xa4:y=bus.read(fetch());nz(y);return 3;case 0xa6:x=bus.read(fetch());nz(x);return 3;
    case 0xac:y=bus.read(word());nz(y);return 4;case 0xae:x=bus.read(word());nz(x);return 4;
    case 0xb4:y=bus.read(u8(fetch()+x));nz(y);return 4;case 0xb6:x=bus.read(u8(fetch()+y));nz(x);return 4;
    case 0xbc:base=word();at=u16(base+x);y=bus.read(at);nz(y);return 4+crossed(base,at);
    case 0xbe:base=word();at=u16(base+y);x=bus.read(at);nz(x);return 4+crossed(base,at);
    case 0xc0:compare(y,fetch());return 2;case 0xe0:compare(x,fetch());return 2;
    case 0xc4:compare(y,bus.read(fetch()));return 3;case 0xe4:compare(x,bus.read(fetch()));return 3;
    case 0xcc:compare(y,bus.read(word()));return 4;case 0xec:compare(x,bus.read(word()));return 4;
    case 0xcb:waiting=true;return 3;case 0xdb:stopped=true;return 3;
    case 0xea:return 2;
    case 0x02:case 0x22:case 0x42:case 0x62:case 0x82:case 0xc2:case 0xe2:fetch();return 2;
    case 0x44:fetch();return 3;case 0x54:case 0xd4:case 0xf4:fetch();return 4;
    case 0x5c:word();return 8;case 0xdc:case 0xfc:word();return 4;
    default:return 1; // Remaining reserved one-byte CMOS NOPs.
    }
}
}
