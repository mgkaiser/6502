#include "machine.hpp"
#include <algorithm>
#include <cstdlib>
#include <fstream>
#include <regex>
#include <stdexcept>

namespace mgk {
// Shared nearest-neighbor axis mapping for affine draw and scanout.
static int affine_axis(std::int64_t q,unsigned n,unsigned mode){
    auto i=q>=0?q/65536:-((-q+65535)/65536);
    if(i>=0&&i<n)return int(i);
    if(mode==1)return i<0?0:int(n-1);
    if(mode==2)return int(std::uint64_t(i)&(n-1));
    return -1;
}
template<class Read> static u32 affine_le(Read read,unsigned offset,unsigned n){
    u32 v=0;for(unsigned i=0;i<n;++i)v|=u32(read(offset+i))<<(8*i);return v;
}
static std::int64_t affine_signed32(u32 n){
    return std::int64_t(n)-(n&0x80000000u?0x100000000LL:0);
}

static void load_init(const std::filesystem::path& file,std::array<u8,0x20000>& rom,
                      bool extra){
    std::ifstream in(file);
    if(!in)throw std::runtime_error("Cannot open "+file.string());
    const std::regex assignment(extra?
        R"(^\s*extra_rom\[17'h([0-9a-fA-F]+)\]\s*=\s*8'h([0-9a-fA-F]+);\s*$)":
        R"(^\s*rom\[14'h([0-9a-fA-F]+)\]\s*=\s*8'h([0-9a-fA-F]+);\s*$)");
    std::string text;std::smatch m;unsigned count=0;
    while(std::getline(in,text)){
        if(text.find_first_not_of(" \t\r")==std::string::npos ||
           text.find_first_not_of(" \t")==text.find("//"))continue;
        if(!std::regex_match(text,m,assignment))throw std::runtime_error("Invalid ROM assignment in "+file.string()+": "+text);
        auto addr=std::stoul(m[1],nullptr,16),v=std::stoul(m[2],nullptr,16);
        if(addr>=(extra?0x1c000:0x4000)||v>255)throw std::runtime_error("ROM assignment out of range");
        auto dest=extra?addr+0x2000:addr<0x2000?addr:addr+0x1c000;
        rom[dest]=u8(v);++count;
    }
    if(!count)throw std::runtime_error("Empty ROM file: "+file.string());
}
void Machine::load_rom(const std::filesystem::path& root){
    rom.fill(0xea);load_init(root/"rom_init.vh",rom,false);load_init(root/"rom_banks_init.vh",rom,true);
}
void Machine::mount_sd(const std::filesystem::path& root,const std::filesystem::path& image){
    spi.card.mount(root/"sd_tests_init.vh",image);
}
void Machine::reset(){
    spi.reset();blit={};gdc={};reu={};geometry={};math={};scan={};
    sprite_enabled=sprite_collisions=0;sprite_owner.fill(0xff);
    ram.fill(0);vram.fill(0);video.fill(0);unsupported_reads.fill(0);unsupported_writes.fill(0);
    video[7]=4;video[10]=8;video[13]=12;video[16]=16;video[19]=24;video[25]=32;video[26]=30;
    bank=mode=raster_compare=legacy_arm=0;speed=8;increment=1;pointer=pending=enabled=0;
    irq_global=nmi_pending=false;keys.clear();timers={};
    cycles=instructions=frames=0;line=line_position=0;bench_origin=bench_snapshot=0;
    frame_snapshot=missed=missed_snapshot=0;interval=1;phase=active_page=target_page=0;
    flip_pending=flip_done=flip_override=false;cpu.reset();
}
u32 Machine::base(unsigned offset)const{return (video[offset]|(u32(video[offset+1])<<8)|(u32(video[offset+2])<<16))&vram_mask;}
u8 Machine::read(u16 at){
    if(at<0xbf00)return ram[at];
    if(at>=0xe000)return rom[0x1e000+(at-0xe000)];
    if(at>=0xc000)return bank<15?rom[bank*0x2000+(at-0xc000)]:0xea;
    u8 r=u8(at);
    if(r<0x36){
        if(r>=0x1d&&r<=0x24)return u8(sprite_collisions>>((r-0x1d)*8));
        if(r==0x26)return blit.busy?1:0;
        return video[r];
    }
    if(r==0x36)return u8((gdc.busy?1:0)|(gdc.done?2:0)|(gdc.error?4:0));
    if(r>=0x37&&r<=0x3e)return gdc.cfg[r-0x37];
    if(r==0x3f)return gdc.irq_enable?1:0;
    if(r>=0x80&&r<=0x8d){
        if(r<0x84)return u8(pending>>((r-0x80)*8));
        if(r<0x88)return u8(enabled>>((r-0x84)*8));
        if(r==0x8c){for(unsigned i=0;i<32;++i)if((pending&enabled)&(u32(1)<<i))return u8(i);return 0xff;}
        if(r==0x8d)return irq_global?1:0;
        return 0xff;
    }
    if(r>=0x90&&r<=0x9f){auto& t=timers[(r-0x90)/4];switch(r&3){
        case 0:return u8(t.reload);case 1:return u8(t.reload>>8);case 2:return t.control;default:return u8(t.count>>8);}}
    if(r>=0xb0&&r<=0xbf)return math.read(r-0xb0);
    if(r>=0xc0&&r<=0xcf)return read_reu(r-0xc0);
    if(r>=0xe8&&r<=0xeb)return u8(bench_snapshot>>((r-0xe8)*8));
    if(r>=0x42&&r<=0x45)return u8(frame_snapshot>>((r-0x42)*8));
    if(r>=0x46&&r<=0x49)return u8(missed_snapshot>>((r-0x46)*8));
    if(r==0x4a)return u8((scan.active?1:0)|(scan.pending?2:0)|(scan.error?4:0));
    if(r>=0x4b&&r<=0x59)return scan.shadow[r-0x4b];

    switch(r){
    case 0x40:return interval;case 0x41:return phase;
    case 0xec:return 1;case 0xed:return speed;
    case 0xf0:return u8(pointer);case 0xf1:return u8(pointer>>8);case 0xf2:return u8(pointer>>16);
    case 0xf3:{if(blit.busy)++blit.hold;if(gdc.busy)++gdc.hold;if(reu.busy&&reu.op>=3)++reu.hold;auto v=vread(pointer);increment_pointer();return v;}
    case 0xf4:return increment;case 0xf5:return mode;case 0xf6:return legacy_arm;case 0xf7:return raster_compare;
    case 0xf8:{if(keys.empty())return 0;auto v=keys.front();keys.pop_front();return v;}
    case 0xf9:return keys.empty()?0:((keys.front()==3||keys.front()==27)?3:1);
    case 0xfa:return 0;case 0xfb:return spi.result;case 0xfc:return spi.status();case 0xfd:return bank;
    case 0xff:return u8((flip_pending?128:0)|(flip_done?64:0)|(flip_override?32:0)|active_page);
    default:++unsupported_reads[r];return 0xff;
    }
}
void Machine::write(u16 at,u8 v){
    if(at<0xbf00){ram[at]=v;return;}if(at>=0xc000)return;
    u8 r=u8(at);
    if(r<0x36){video[r]=v;if(r==0x26&&(v&1))start_blit(v);if(r==0x25&&(v&1))sprite_collisions=0;return;}
    if(r==0x36){command_gdc(v);return;}
    if(r>=0x37&&r<=0x3e){gdc.cfg[r-0x37]=v;return;}
    if(r==0x3f){gdc.irq_enable=v&1;return;}
    if(r==0x4a){
        if(v&4)scan.error=false;
        if((v&0xf0)||(v&3)==3)scan.error=true;
        else if(v&3){
            const auto& q=scan.shadow;
            auto le=[&](unsigned at,unsigned n){return affine_le([&](unsigned i){return q[i];},at,n);};
            auto flags=q[0];unsigned sw=le(6,2),sh=le(8,2),ss=le(10,2),um=(flags>>1)&3,vm=(flags>>3)&3;
            auto pow2=[](unsigned n){return n&&!(n&(n-1));};
            bool invalid=(flags&0xe0)||um==3||vm==3||!sw||sw>1024||!sh||sh>1024||ss<sw||
                (um==2&&!pow2(sw))||(vm==2&&!pow2(sh))||
                u64(le(3,3))+u64(sh-1)*ss+sw-1>=0x3f900||u64(le(12,3))+3839>=0x3f900;
            if(scan.pending||((v&1)&&invalid))scan.error=true;
            else{scan.pending=true;scan.disable_pending=v&2;}
        }
        return;
    }
    if(r>=0x4b&&r<=0x59){if(scan.pending)scan.error=true;else scan.shadow[r-0x4b]=v;return;}

    if(r>=0x84&&r<=0x87){unsigned shift=(r-0x84)*8;enabled=(enabled&~(u32(255)<<shift))|(u32(v)<<shift);return;}
    if(r>=0x88&&r<=0x8b){
        pending&=~(u32(v)<<((r-0x88)*8));
        if((video[0x25]&2)&&sprite_collisions)pending|=1u<<7;
        return;
    }
    if(r==0x8d){irq_global=v&1;return;}
    if(r>=0x90&&r<=0x9f){auto& t=timers[(r-0x90)/4];switch(r&3){
        case 0:t.reload=u16((t.reload&0xff00)|v);break;case 1:t.reload=u16((t.reload&255)|(v<<8));break;
        case 2:t.control=v&3;t.count=t.reload;break;case 3:t.count=t.reload;break;}return;}
    if(r>=0xb0&&r<=0xbf){math.write(r-0xb0,v);return;}
    if(r>=0xc0&&r<=0xcf){write_reu(r-0xc0,v);return;}
    if(r>=0xe8&&r<=0xeb){if(v==0)bench_origin=u32(cycles);else bench_snapshot=u32(cycles)-bench_origin;return;}
    switch(r){
    case 0x40:if(!flip_pending&&v>=1&&v<=4){interval=v;phase=0;missed=0;}break;
    case 0x41:frame_snapshot=u32(frames);missed_snapshot=missed;break;
    case 0xed:if(v==1||v==2||v==4||v==8)speed=v;break;
    case 0xf0:pointer=(pointer&0x3ff00)|v;break;
    case 0xf1:pointer=(pointer&0x300ff)|(u32(v)<<8);break;
    case 0xf2:pointer=(pointer&0xffff)|(u32(v&3)<<16);break;
    case 0xf3:if(blit.busy)++blit.hold;if(gdc.busy)++gdc.hold;if(reu.busy&&reu.op>=3)++reu.hold;vwrite(pointer,v);increment_pointer();break;
    case 0xf4:increment=v;break;case 0xf5:mode=v&3;break;
    case 0xf6:legacy_arm=v&3;break;case 0xf7:raster_compare=v;break;
    case 0xfa:if(v&2)keys.clear();break;
    case 0xfb:spi.send(v);break;case 0xfc:spi.control(v);break;
    case 0xfd:bank=v;break;
    case 0xff:if(!flip_pending&&geometry.stage!=Geometry::Stage::Raster&&geometry.stage!=Geometry::Stage::Present){if((v&128)&&(v&3)!=3){target_page=v&3;flip_pending=true;flip_done=false;}else if(v&64){flip_override=false;flip_done=false;}}break;
    default:++unsupported_writes[r];break;
    }
}
bool Machine::key(u8 code){
    code&=127;if(code==0x1c){nmi_pending=true;return true;}
    if(keys.size()==16)return false;
    keys.push_back(code);return true;
}
void Machine::vwrite(u32 address,u8 v){
    address&=vram_mask;
    vram[address]=v;
    if(address>=0x3f900&&address<0x3fd00&&(address&15)==5){
        auto bit=u64(1)<<((address-0x3f900)/16);
        if(v&1)sprite_enabled|=bit;else sprite_enabled&=~bit;
    }
}
template<class Callback>
void Machine::sprite_row(unsigned n,unsigned y,Callback&& pixel)const{
    const auto desc=0x3f900+16*n;
    const unsigned sx=vread(desc),sy=vread(desc+1),flags=vread(desc+5);
    if(!(flags&1)||y<sy)return;
    unsigned gy=y-sy;
    if(flags&4)gy/=2;
    if(gy>=8)return;
    if(flags&32)gy=7-gy;
    auto ptr=u32(vread(desc+2))|(u32(vread(desc+3))<<8)|(u32(vread(desc+4)&3)<<16);
    auto bits=vread(ptr+gy);
    if(!bits)return;
    const unsigned size=flags&2?16:8;
    for(unsigned offset=0;offset<size&&sx+offset<width;++offset){
        unsigned gx=flags&2?offset/2:offset;
        if(flags&16)gx=7-gx;
        unsigned code=flags&8?(bits>>(6-2*(gx/2)))&3:(bits>>(7-gx))&1;
        if(code)pixel(sx+offset,vread(desc+5+code),bool(flags&64));
    }
}
void Machine::sprite_groups(unsigned start,unsigned end){
    // RTL builds the next visible line in descending sprite order over
    // 256 clocks. Aggregate each four-clock descriptor group at its end.
    unsigned y=(line+1)%lines;
    if(y>=height)return;
    for(unsigned group=start/4;group<std::min(end,256u)/4;++group){
        unsigned n=63-group;
        if(!(sprite_enabled&(u64(1)<<n)))continue;
        sprite_row(n,y,[&](unsigned x,u8,bool){
            auto& owner=sprite_owner[x];
            if(owner!=0xff)sprite_collisions|=(u64(1)<<n)|(u64(1)<<owner);
            owner=u8(n);
        });
    }
}
void Machine::advance_raster(unsigned elapsed){
    if(!sprite_enabled){
        // Common no-sprite path: skip prefetch work altogether.
        line_position+=elapsed;
        while(line_position>=line_cycles){
            line_position-=line_cycles;line=(line+1)%lines;
            sprite_owner.fill(0xff);on_line();
        }
        return;
    }
    while(elapsed){
        auto step=std::min(elapsed,line_cycles-line_position);
        auto end=line_position+step;
        if(line_position<256)sprite_groups(line_position,end);
        line_position=end;elapsed-=step;
        if(line_position==line_cycles){
            line_position=0;line=(line+1)%lines;
            sprite_owner.fill(0xff);on_line();
        }
    }
}
void Machine::on_line(){
    if(line==height){
        ++frames;pending|=1;
        if(scan.pending){
            scan.pending=false;
            if(scan.disable_pending)scan.active=false;
            else{scan.active=true;scan.active_cfg=scan.shadow;}
        }

        legacy_arm&=~1;
        if(phase==0){
            phase=interval-1;
            if(flip_pending){active_page=target_page;flip_pending=false;flip_done=flip_override=true;}
            else if(interval!=1)++missed;
        }else --phase;
    }
    if(line<height&&line==raster_compare){pending|=2;legacy_arm&=~2;}
}
void Machine::start_blit(u8 value){
    if(blit.busy)return;
    auto reg16=[this](unsigned at){return u16(video[at]|(video[at+1]<<8));};
    auto w=reg16(0x2d),h=reg16(0x2f);if(!w||!h)return; // RTL ignores zero sizes
    blit={true,bool(value&2),base(0x27),base(0x2a),w,h,
          reg16(0x31),reg16(0x33),0,0,video[0x35],1};
}
void Machine::blit_pixel(){
    // Forward byte ordering preserves overlapping copies, as in RTL.
    vwrite(blit.dest+blit.x,blit.fill?blit.value:vread(blit.source+blit.x));
    if(++blit.x==blit.width){
        blit.x=0;blit.source=(blit.source+blit.source_stride)&vram_mask;
        blit.dest=(blit.dest+blit.dest_stride)&vram_mask;
        if(++blit.y==blit.height)blit.busy=false;
    }
}
void Machine::advance_blit(unsigned elapsed){
    auto available=elapsed-std::min(elapsed,blit.hold);blit.hold=0;
    while(blit.busy&&available--)blit_pixel();
}
void Machine::command_gdc(u8 value){
    if(geometry.stage==Geometry::Stage::Raster)return; // automatic rasterizer owns command/status
    if(value&2)gdc.done=false;
    if(value&4)gdc.error=false;
    if(!(value&1))return;
    if(gdc.busy){gdc.error=true;return;}
    gdc.busy=true;gdc.done=gdc.error=false;gdc.active_irq=gdc.irq_enable;
    gdc.op=(value>>3)&7;gdc.starting=true;gdc.hold=0;
    gdc.list_mode=gdc.op==3;gdc.fetch_latched=false;gdc.field=0;
    gdc.stage=gdc.list_mode?Gdc::Stage::Fetch:Gdc::Stage::Setup;
    if(gdc.list_mode){
        gdc.pc=u32(gdc.cfg[0])|(u32(gdc.cfg[1])<<8)|(u32(gdc.cfg[2])<<16);
        gdc.remaining=unsigned(gdc.cfg[3])|(unsigned(gdc.cfg[4])<<8);
    }
}
void Machine::finish_gdc(bool error){
    gdc.busy=false;
    if(error)gdc.error=true;else gdc.done=true;
    if(gdc.active_irq)pending|=1u<<4;
}
void Machine::gdc_record_done(){
    if(gdc.list_mode){gdc.field=0;gdc.stage=Gdc::Stage::Fetch;}
    else finish_gdc(false);
}
void Machine::gdc_line(int x1,int y1,int x2,int y2){
    gdc.x=x1;gdc.y=y1;gdc.tx=x2;gdc.ty=y2;
    gdc.dx=std::abs(x2-x1);gdc.dy=std::abs(y2-y1);
    gdc.major=std::max(gdc.dx,gdc.dy);gdc.ax=gdc.ay=gdc.major/2;
}
void Machine::gdc_fetch(bool list_available){
    using Stage=Gdc::Stage;
    // The REU's registered request/valid port takes two clocks per byte.
    // Once the byte is latched it can be consumed even if DMA just started.
    if(!gdc.remaining||gdc.pc>=reu_capacity){finish_gdc(true);return;}
    if(!gdc.fetch_latched){
        if(list_available){gdc.fetch_byte=reu_memory[gdc.pc];gdc.fetch_latched=true;}
        return;
    }
    auto byte=gdc.fetch_byte;gdc.fetch_latched=false;++gdc.pc;--gdc.remaining;
    if(gdc.stage==Stage::AffineFetch){
        gdc.affine.payload[gdc.field++]=byte;
        if(gdc.field==(gdc.op==8?64u:52u)){gdc.field=0;gdc.stage=Stage::AffineSetup;}
    }else if(gdc.stage==Stage::PolyFetch){
        if(!gdc.field){
            gdc.vx[gdc.vi]=byte;gdc.field=1;
            gdc.scan_left=std::min(gdc.scan_left,int(byte));gdc.scan_right=std::max(gdc.scan_right,int(byte));
        }else{
            gdc.vy[gdc.vi]=byte;gdc.field=0;
            gdc.scan_min=std::min(gdc.scan_min,int(byte));gdc.scan_max=std::max(gdc.scan_max,int(byte));
            if(++gdc.vi==gdc.vertices){gdc.ei=0;gdc.stage=Stage::PolyEdge;}
        }
    }else if(!gdc.field){
        if(byte==0xff){finish_gdc(false);return;}
        if(byte>8||byte==3){finish_gdc(true);return;}
        gdc.op=byte;
        if(byte==7||byte==8){gdc.field=0;gdc.stage=Stage::AffineFetch;}else gdc.field=1;
    }else{
        gdc.args[gdc.field-1]=byte;
        if(gdc.field==8){gdc.field=0;gdc.stage=Stage::Setup;}
        else ++gdc.field;
    }
}
void Machine::gdc_setup(){
    using Stage=Gdc::Stage;
    const auto& cfg=gdc.list_mode?gdc.args:gdc.cfg;
    gdc.base=u32(cfg[5])|(u32(cfg[6])<<8)|(u32(cfg[7])<<16);
    if(gdc.op==3||gdc.op==7||cfg[7]>3||gdc.base+width*height>0x3f900){
        finish_gdc(true);return;
    }
    gdc.color=cfg[4];
    if(gdc.op==4||gdc.op==5){
        if(!gdc.list_mode||cfg[0]<3||cfg[0]>16){finish_gdc(true);return;}
        gdc.vertices=cfg[0];gdc.vi=gdc.field=0;
        gdc.scan_min=gdc.scan_left=255;gdc.scan_max=gdc.scan_right=0;
        gdc.stage=Stage::PolyFetch;return;
    }
    gdc_line(cfg[0],cfg[1],cfg[2],cfg[3]);
    gdc.left=std::min(cfg[0],cfg[2]);gdc.right=std::max(cfg[0],cfg[2]);
    gdc.top=std::min(cfg[1],cfg[3]);gdc.bottom=std::max(cfg[1],cfg[3]);
    if(gdc.op!=0){gdc.x=gdc.left;gdc.y=gdc.top;}
    if(gdc.op==6){
        gdc.x=gdc.y=gdc.left=gdc.top=0;
        gdc.right=width-1;gdc.bottom=height-1;
    }
    gdc.stage=Stage::Draw;
}
// List-only affine record, signed Q16.16 inverse map. All address
// arithmetic is validated before clipping, including overlapping envelopes.
void Machine::gdc_affine_setup(){
    using Stage=Gdc::Stage;
    auto& a=gdc.affine;
    auto le=[&](unsigned offset,unsigned n){
        u32 value=0;
        for(unsigned i=0;i<n;++i)value|=u32(a.payload[offset+i])<<(8*i);
        return value;
    };
    auto sign16=[&](unsigned offset){auto n=le(offset,2);return int(n)-(n&0x8000?65536:0);};
    auto sign32=[&](unsigned offset){auto n=le(offset,4);return std::int64_t(n)-(n&0x80000000?0x100000000LL:0);};
    a.flags=a.payload[0];a.key=a.payload[1];
    a.src=le(2,3);a.sw=le(5,2);a.sh=le(7,2);a.ss=le(9,2);
    u32 dest=le(11,3);
    a.ds=le(14,2);unsigned dw=le(16,2),dh=le(18,2);
    int rx=sign16(20),ry=sign16(22),rw=int(le(24,2)),rh=int(le(26,2));
    auto um=(a.flags>>1)&3,vm=(a.flags>>3)&3;
    auto pow2=[](unsigned n){return n&&!(n&(n-1));};
    a.error=true;gdc.stage=Stage::AffineDone;
    if((a.flags&0xe0)||um==3||vm==3||!a.sw||a.sw>1024||!a.sh||a.sh>1024||a.ss<a.sw||
       !dw||dw>width||!dh||dh>height||a.ds<dw||rw<1||rw>1024||rh<1||rh>1024||
       (um==2&&!pow2(a.sw))||(vm==2&&!pow2(a.sh)))return;
    u64 send=u64(a.src)+u64(a.sh-1)*a.ss+a.sw-1;
    u64 dend=u64(dest)+u64(dh-1)*a.ds+dw-1;
    if(send>=0x3f900||dend>=0x3f900||(a.src<=dend&&dest<=send))return;
    int left=std::max(rx,0),top=std::max(ry,0),right=std::min(rx+rw,int(dw)),bottom=std::min(ry+rh,int(dh));
    if(gdc.op==8){
        std::array<int,3> x{},y{};
        for(unsigned i=0;i<3;++i){x[i]=sign16(52+4*i);y[i]=sign16(54+4*i);}
        auto cross=[](int ax,int ay,int bx,int by){return std::int64_t(ax)*by-std::int64_t(ay)*bx;};
        auto area=cross(x[1]-x[0],y[1]-y[0],x[2]-x[0],y[2]-y[0]);
        if(!area)return;
        if(area<0){std::swap(x[1],x[2]);std::swap(y[1],y[2]);}
        for(unsigned i=0;i<3;++i){
            unsigned j=(i+1)%3;int dx=x[j]-x[i],dy=y[j]-y[i];
            a.edge[i]=a.edge_row[i]=cross(dx,dy,left-x[i],top-y[i]);
            a.edge_dx[i]=-dy;a.edge_dy[i]=dx;
            a.top_left[i]=dy<0||(dy==0&&dx>0);
        }
    }
    a.error=false;
    if(left>=right||top>=bottom)return;
    a.left=a.x=unsigned(left);a.y=unsigned(top);a.right=unsigned(right);a.bottom=unsigned(bottom);
    a.skip_x=unsigned(left-rx);a.skip_y=unsigned(top-ry);
    a.row_u=sign32(28);a.row_v=sign32(32);
    a.dux=sign32(36);a.dvx=sign32(40);a.duy=sign32(44);a.dvy=sign32(48);
    a.dest_addr=a.dest_row=dest+a.y*a.ds+a.left;
    gdc.stage=Stage::AffineAlign;
}
void Machine::gdc_affine_next(){
    using Stage=Gdc::Stage;
    auto& a=gdc.affine;
    if(++a.x==a.right){
        if(++a.y==a.bottom){gdc.stage=Stage::AffineDone;return;}
        a.x=a.left;a.row_u+=a.duy;a.row_v+=a.dvy;a.u=a.row_u;a.v=a.row_v;
        a.dest_row+=a.ds;a.dest_addr=a.dest_row;
        if(gdc.op==8)for(unsigned i=0;i<3;++i)a.edge[i]=(a.edge_row[i]+=a.edge_dy[i]);
    }else{a.u+=a.dux;a.v+=a.dvx;++a.dest_addr;
        if(gdc.op==8)for(unsigned i=0;i<3;++i)a.edge[i]+=a.edge_dx[i];
    }
    gdc.stage=Stage::AffineSample;
}
void Machine::gdc_affine_cycle(bool grant){
    using Stage=Gdc::Stage;
    auto& a=gdc.affine;
    switch(gdc.stage){
    case Stage::AffineSetup:gdc_affine_setup();break;
    case Stage::AffineAlign:
        if(a.skip_x){--a.skip_x;a.row_u+=a.dux;a.row_v+=a.dvx;}
        else if(a.skip_y){--a.skip_y;a.row_u+=a.duy;a.row_v+=a.dvy;}
        else{a.u=a.row_u;a.v=a.row_v;gdc.stage=Stage::AffineSample;}
        break;
    case Stage::AffineSample:{
        int sx=affine_axis(a.u,a.sw,(a.flags>>1)&3),sy=affine_axis(a.v,a.sh,(a.flags>>3)&3);
        bool covered=true;
        if(gdc.op==8)for(unsigned i=0;i<3;++i)if(a.edge[i]<0||(a.edge[i]==0&&!a.top_left[i]))covered=false;
        if(sx<0||sy<0||!covered)gdc_affine_next();
        else if(grant){a.texel=vread(a.src+unsigned(sy)*a.ss+unsigned(sx));gdc.stage=Stage::AffineCapture;}
        break;
    }
    case Stage::AffineCapture:
        if((a.flags&1)&&a.texel==a.key)gdc_affine_next();
        else gdc.stage=Stage::AffineWrite;
        break;
    case Stage::AffineWrite:
        if(grant){vwrite(a.dest_addr,a.texel);gdc_affine_next();}
        break;
    case Stage::AffineDone:
        if(a.error)finish_gdc(true);else gdc_record_done();
        break;
    default:break;
    }
}
void Machine::gdc_polygon(bool grant){
    using Stage=Gdc::Stage;
    if(gdc.stage==Stage::Scan){
        // Half-open even-odd fill, as in the RTL: toggle at the crossing
        // before deciding whether to draw. The lower and right endpoints
        // are excluded, so adjacent triangles share an edge without overlap.
        bool inside=gdc.parity!=gdc.crossings.test(gdc.x);
        if(inside&&!grant)return;
        if(inside)vwrite(gdc.base+unsigned(gdc.y)*width+unsigned(gdc.x),gdc.color);
        gdc.parity=inside;
        if(gdc.x==gdc.scan_right){
            if(gdc.y+1==gdc.scan_max||gdc.y==int(height)-1)gdc_record_done();
            else{
                ++gdc.y;gdc.ei=0;gdc.crossings.reset();gdc.stage=Stage::PolyTest;
            }
        }else ++gdc.x;
        return;
    }
    auto e0=gdc.ei,e1=(e0+1)%gdc.vertices;
    bool forward=gdc.vy[e0]<=gdc.vy[e1];
    auto lo=forward?e0:e1,hi=forward?e1:e0;
    int lx=gdc.vx[lo],ly=gdc.vy[lo],hx=gdc.vx[hi],hy=gdc.vy[hi];
    auto next_edge=[&](){
        if(gdc.ei+1==gdc.vertices){gdc.x=gdc.scan_left;gdc.parity=false;gdc.stage=Stage::Scan;}
        else{++gdc.ei;gdc.stage=Stage::PolyTest;}
    };
    switch(gdc.stage){
    case Stage::PolyEdge:
        if(gdc.op==4){
            gdc_line(gdc.vx[e0],gdc.vy[e0],gdc.vx[e1],gdc.vy[e1]);
            gdc.stage=Stage::Draw;
        }else{
            gdc.edge_x[e0]=lx;gdc.edge_rem[e0]=0;
            if(gdc.ei+1==gdc.vertices){
                if(gdc.scan_min>=int(height)||gdc.scan_min==gdc.scan_max)gdc_record_done();
                else{gdc.y=gdc.scan_min;gdc.ei=0;gdc.crossings.reset();gdc.stage=Stage::PolyTest;}
            }else ++gdc.ei;
        }
        break;
    case Stage::PolyTest:
        if(gdc.y>=ly&&gdc.y<hy){
            int intersection=gdc.edge_x[e0]+(hx>=lx&&gdc.edge_rem[e0]!=0?1:0);
            gdc.crossings.flip(unsigned(intersection));
            gdc.accum=gdc.edge_rem[e0]+std::abs(hx-lx);
            gdc.next_x=gdc.edge_x[e0];gdc.stage=Stage::Divide;
        }else next_edge();
        break;
    case Stage::Divide:
        // Keep the RTL's incremental quotient/remainder timing: one
        // subtraction per master clock, not host division or a pixel shortcut.
        if(gdc.accum>=hy-ly){
            gdc.accum-=hy-ly;gdc.next_x+=hx>=lx?1:-1;
        }else{
            gdc.edge_x[e0]=gdc.next_x;gdc.edge_rem[e0]=gdc.accum;next_edge();
        }
        break;
    default:break;
    }
}
void Machine::gdc_cycle(bool grant,bool list_available){
    using Stage=Gdc::Stage;
    if(gdc.starting){gdc.starting=false;return;}
    if(gdc.stage==Stage::Fetch||gdc.stage==Stage::PolyFetch||gdc.stage==Stage::AffineFetch){gdc_fetch(list_available);return;}
    if(gdc.stage==Stage::Setup){gdc_setup();return;}
    if(gdc.stage>=Stage::AffineSetup){gdc_affine_cycle(grant);return;}
    if(gdc.stage!=Stage::Draw){gdc_polygon(grant);return;}
    // Rectangles scan the full bounds; outline interiors and clipped rows
    // advance without a VRAM grant, just like visible polygon edge clipping.
    bool edge=gdc.x==gdc.left||gdc.x==gdc.right||gdc.y==gdc.top||gdc.y==gdc.bottom;
    bool draw=gdc.y<int(height)&&(gdc.op!=1||edge);
    if(draw&&!grant)return;
    if(draw)vwrite(gdc.base+unsigned(gdc.y)*width+unsigned(gdc.x),gdc.color);
    if(gdc.op==0||gdc.op==4){
        if(gdc.x==gdc.tx&&gdc.y==gdc.ty){
            if(gdc.op==4&&gdc.ei+1<gdc.vertices){++gdc.ei;gdc.stage=Stage::PolyEdge;}
            else gdc_record_done();
            return;
        }
        // Match both unsigned half-major accumulators and tie behavior.
        gdc.ax+=gdc.dx;gdc.ay+=gdc.dy;
        if(gdc.ax>=gdc.major){gdc.ax-=gdc.major;gdc.x+=gdc.x<gdc.tx?1:-1;}
        if(gdc.ay>=gdc.major){gdc.ay-=gdc.major;gdc.y+=gdc.y<gdc.ty?1:-1;}
    }else{
        if(gdc.x==gdc.right&&gdc.y==gdc.bottom){gdc_record_done();return;}
        if(gdc.x==gdc.right){gdc.x=gdc.left;++gdc.y;}else ++gdc.x;
    }
}
// Exact quarter-wave ROM from math_accel.v, Q8.8. The low phase byte
// is retained in the angle register but ignored by the trig operation.
static u16 math_sine(u8 phase){
    static constexpr std::array<u16,65> magnitude{
        0,6,13,19,25,31,38,44,50,56,62,68,74,
        80,86,92,98,104,109,115,121,126,132,137,142,147,
        152,157,162,167,172,177,181,185,190,194,198,202,206,
        209,213,216,220,223,226,229,231,234,237,239,241,243,
        245,247,248,250,251,252,253,254,255,255,256,256,256
    };
    unsigned index=phase&63;
    if(phase&64)index=64-index;
    return u16((phase&128)?-int(magnitude[index]):int(magnitude[index]));
}
static std::int64_t math_signed16(u16 value){
    return std::int64_t(value)-(value&0x8000?65536:0);
}
u8 Machine::Math::read(unsigned reg)const{
    switch(reg){
    case 0:return u8(a);case 1:return u8(a>>8);
    case 2:return u8(b);case 3:return u8(b>>8);
    case 4:case 5:case 6:case 7:return u8(result>>(8*(reg-4)));
    case 8:return u8(angle);case 9:return u8(angle>>8);
    case 10:return u8(wide?remainder:sine);
    case 11:return u8((wide?remainder:sine)>>8);
    case 12:return u8(cosine);case 13:return u8(cosine>>8);
    case 14:return u8((remaining?1:0)|(error?2:0));
    case 15:return 127;
    default:return 255;
    }
}
void Machine::Math::write(unsigned reg,u8 value){
    // RTL discards every write during the iterative division.
    if(remaining)return;
    auto byte=[&](u16& dest,bool high){
        dest=high?u16((dest&255)|(u16(value)<<8)):u16((dest&0xff00)|value);
    };
    switch(reg){
    case 0:case 1:byte(a,reg&1);return;
    case 2:case 3:byte(b,reg&1);return;
    case 8:case 9:byte(angle,reg&1);return;
    case 14:break;
    default:return;
    }
    // Any command clears the previous error and wide-remainder selector,
    // including undefined commands. Result and trig registers persist.
    error=wide=false;
    if(value==0){result=u32(a)*b;return;}
    if(value==1){result=u32(math_signed16(a)*math_signed16(b));return;}
    if(value==2){sine=math_sine(u8(angle>>8));cosine=math_sine(u8((angle>>8)+64));return;}
    if(value>7)return;
    u32 wide_num=(u32(angle)<<16)|a;
    if(!b||(value==7&&wide_num==0x80000000u&&b==0xffff)){
        error=true;result=0;remainder=0;return;
    }
    // Host division computes the same answer as the RTL restoring divider.
    // Keep it private until the full 32 master-clock latency has elapsed.
    std::int64_t dividend=value>=6?std::int64_t(wide_num):
        value==5?65536:value==4?math_signed16(a)*256:std::int64_t(a)*256;
    if(value==7&&(wide_num&0x80000000u))dividend-=0x100000000LL;
    auto divisor=(value==4||value==7)?math_signed16(b):std::int64_t(b);
    next_result=u32(dividend/divisor);
    next_remainder=u16(dividend%divisor);
    wide=value>=6;remaining=32;
}
void Machine::Math::advance(unsigned elapsed){
    if(!remaining)return;
    if(elapsed<remaining){remaining-=elapsed;return;}
    remaining=0;result=next_result;
    if(wide)remainder=next_remainder;
}
u8 Machine::read_reu(unsigned reg)const{
    switch(reg){
    case 0:return u8((reu_busy()?1:0)|(reu.done?2:0)|(reu.error?4:0));
    case 1:return 0;
    case 2:return u8(reu.host_cfg);case 3:return u8(reu.host_cfg>>8);
    case 4:return u8(reu.offset_cfg);case 5:return u8(reu.offset_cfg>>8);
    case 6:return u8(reu.offset_cfg>>16);
    case 7:return u8(reu.len_cfg);case 8:return u8(reu.len_cfg>>8);
    case 9:return reu.video_hi;case 10:return reu.irq_enable?1:0;
    case 11:return reu.fill;case 12:return reu_bits;
    default:return 0xff;
    }
}
void Machine::finish_reu(bool error){
    reu.busy=false;reu.done=!error;reu.error=error;reu.remaining=0;
    if(reu.irq_enable)pending|=1u<<3;
}
void Machine::write_reu(unsigned reg,u8 v){
    if(reu_busy())return; // includes status/ack, command and geometry writes
    switch(reg){
    case 0:if(v&2)reu.done=false;if(v&4)reu.error=false;break;
    case 1:if(v&128){
        reu.done=reu.error=false;
        unsigned op=v&127,length=reu.len_cfg?reu.len_cfg:65536u;
        u32 host=reu.host_cfg;
        if(op>=3)host|=u32(reu.video_hi)<<16;
        // Validate the entire transfer before touching any memory.
        if(op>4||reu.offset_cfg+length>reu_capacity||
           (op<2&&host+length>ram.size())||
           (op>=3&&host+length>vram.size())){
            finish_reu(true);return;
        }
        reu.busy=true;reu.op=u8(op);reu.host=host;reu.offset=reu.offset_cfg;
        reu.remaining=length;reu.write_phase=false;reu.hold=0;
    }break;
    case 2:reu.host_cfg=u16((reu.host_cfg&0xff00)|v);break;
    case 3:reu.host_cfg=u16((reu.host_cfg&255)|(u16(v)<<8));break;
    case 4:case 5:case 6:{
        unsigned shift=(reg-4)*8;
        reu.offset_cfg=(reu.offset_cfg&~(u32(255)<<shift))|(u32(v)<<shift);
    }break;
    case 7:reu.len_cfg=u16((reu.len_cfg&0xff00)|v);break;
    case 8:reu.len_cfg=u16((reu.len_cfg&255)|(u16(v)<<8));break;
    case 9:reu.video_hi=v&3;break;
    case 10:reu.irq_enable=v&1;break;
    case 11:reu.fill=v;break;
    case 13:reu.geometry_ptr=(reu.geometry_ptr&0x3ff00)|v;break;
    case 14:reu.geometry_ptr=(reu.geometry_ptr&0x300ff)|(u32(v)<<8);break;
    case 15:
        reu.geometry_ptr=(reu.geometry_ptr&0xffff)|(u32(v&3)<<16);
        if(v&128)start_geometry(v);
        break;
    default:break;
    }
}
bool Machine::reu_video_request()const{
    return reu.busy&&((reu.op==3&&!reu.write_phase)||(reu.op==4&&reu.write_phase));
}
void Machine::reu_cycle(bool grant){
    if(reu_video_request()&&!grant)return;
    if(!reu.write_phase){
        switch(reu.op){
        case 0:reu.data=ram[reu.host];break;
        case 1:case 4:reu.data=reu_memory[reu.offset];break;
        case 3:reu.data=vread(reu.host);break;
        default:break;
        }
        reu.write_phase=true;return;
    }
    switch(reu.op){
    case 0:case 3:reu_memory[reu.offset]=reu.data;break;
    case 1:ram[reu.host]=reu.data;break;
    case 2:reu_memory[reu.offset]=reu.fill;break;
    case 4:vwrite(reu.host,reu.data);break;
    }
    if(--reu.remaining==0){finish_reu(false);return;}
    ++reu.host;++reu.offset;reu.write_phase=false;
}
void Machine::advance_devices(unsigned elapsed,bool defer_reu){
    // Each byte has a READ and WRITE phase; only the appropriate VRAM
    // phase claims the port. CPU > REU video DMA > blitter > GDC.
    // CPU accesses are aggregated at instruction boundaries.
    unsigned bh=std::min(elapsed,blit.hold),gh=std::min(elapsed,gdc.hold);
    unsigned rh=std::min(elapsed,reu.hold);
    blit.hold=gdc.hold=reu.hold=0;
    for(unsigned i=0;i<elapsed&&(blit.busy||gdc.busy||(!defer_reu&&reu.busy));++i){
        bool dma_owned=!defer_reu&&reu_video_request()&&i>=rh;
        bool blit_owned=blit.busy;
        bool list_available=!reu_busy()||geometry.stage==Geometry::Stage::Raster||
            geometry.stage==Geometry::Stage::Present;
        if(!defer_reu&&reu.busy)reu_cycle(i>=rh);
        if(blit_owned&&!dma_owned&&i>=bh)blit_pixel();
        if(gdc.busy)gdc_cycle(!dma_owned&&!blit_owned&&i>=gh,list_available);
    }
}
void Machine::advance(unsigned elapsed,bool defer_reu,bool defer_math){
    cycles+=elapsed;
    if(spi.remaining)spi.advance(elapsed);
    if(!defer_reu&&geometry.stage==Geometry::Stage::Generate)advance_geometry(elapsed);
    if(!defer_math&&math.remaining)math.advance(elapsed);
    if(gdc.busy||(!defer_reu&&reu.busy))advance_devices(elapsed,defer_reu);
    else if(blit.busy)advance_blit(elapsed);
    advance_raster(elapsed);
    if(geometry.busy()&&!defer_reu)service_geometry();
    // Collision is a level source, independent of the PIC enable mask.
    if(elapsed&&(video[0x25]&2)&&sprite_collisions)pending|=1u<<7;
    // Timers run at master frequency, even when CPU speed is reduced.
    for(unsigned i=0;i<timers.size();++i){
        auto& t=timers[i];if(!(t.control&1))continue;
        if(elapsed<=t.count){t.count=u16(t.count-elapsed);continue;}
        pending|=u32(1)<<(9+i);
        if(t.control&2){auto period=unsigned(t.reload)+1;t.count=u16(t.reload-(elapsed-t.count-1)%period);}
        else{t.control&=~1;t.count=t.reload;}
    }
}
void Machine::step(){
    // RAM DMA owns the CPU bus until the transfer is complete. Advance
    // other peripherals in bounded chunks without retiring instructions.
    if(reu.busy&&reu.op<2){
        advance(std::min(256u,reu.remaining*2-unsigned(reu.write_phase)));
        return;
    }
    auto previous_speed=speed;
    bool reu_was_busy=reu_busy(),math_was_busy=math.remaining!=0;
    bool nmi=nmi_pending;nmi_pending=false;
    auto cost=cpu.step(irq_global&&(pending&enabled),nmi);
    // A CPU command write is modeled at the end of the instruction.
    ++instructions;advance(cost*(8/previous_speed),!reu_was_busy&&reu_busy(),!math_was_busy&&math.remaining);
}
void Machine::run_until(u64 target){while(cycles<target&&!cpu.stopped)step();}
std::array<u32,Machine::width*Machine::height> Machine::render()const{
    std::array<u32,width*height> out{};
    unsigned scrollx=video[21]|((video[22]&7)<<8),scrolly=video[23]|((video[24]&7)<<8);
    unsigned mw=video[25]?video[25]:256,mh=video[26]?video[26]:256;
    auto bitmap=flip_override?u32(active_page)*65536:base(0);
    auto cb=base(3),fg=base(6),bg=base(9),c2=base(12),c3=base(15),glyph=base(18);
    std::array<u16,width> overlay;
    const auto& sc=scan.active_cfg;
    auto cfg_le=[&](unsigned at,unsigned n){return affine_le([&](unsigned i){return sc[i];},at,n);};
    unsigned tw=cfg_le(6,2),th=cfg_le(8,2),ts=cfg_le(10,2);
    u32 texture=cfg_le(3,3),table=cfg_le(12,3);

    for(unsigned y=0;y<height;++y){
        if(sprite_enabled){
            overlay.fill(0);
            for(int n=63;n>=0;--n)if(sprite_enabled&(u64(1)<<n))
                sprite_row(unsigned(n),y,[&](unsigned x,u8 color,bool behind){
                    overlay[x]=u16(color|0x100|(behind?0x200:0));
                });
        }
        auto lm=(video[28]&128)&&y>=video[27]?video[28]&3:mode;
        auto wy=y+scrolly;
        std::int64_t su=0,sv=0,du=0,dv=0;
        if(lm==3&&scan.active){
            auto le=[&](unsigned at){return affine_signed32(affine_le([&](unsigned i){return vread(table+y*16+i);},at,4));};
            su=le(0);sv=le(4);du=le(8);dv=le(12);
        }

        for(unsigned x=0;x<width;++x){
            auto wx=x+scrollx;u8 color;bool opaque;
            if(lm==1||lm==2){
                unsigned cell=((wy/8)%mh)*mw+(wx/8)%mw;
                auto row=vread(glyph+vread(cb+cell)*8+(wy&7));
                if(lm==1){
                    opaque=(row&(128>>(wx&7)))!=0;
                    color=vread((opaque?fg:bg)+cell);
                }else{
                    u32 maps[]={bg,fg,c2,c3};
                    unsigned code=(row>>(6-2*((wx&7)/2)))&3;
                    opaque=code!=0;color=vread(maps[code]+cell);
                }
            }else if(lm==3){
                color=sc[2];opaque=false;
                if(scan.active){
                    int u=affine_axis(su,tw,(sc[0]>>1)&3),v=affine_axis(sv,th,(sc[0]>>3)&3);
                    if(u>=0&&v>=0){
                        u8 c=vread(texture+unsigned(v)*ts+unsigned(u));
                        if(!(sc[0]&1)||c!=sc[1]){color=c;opaque=true;}
                    }
                    su+=du;sv+=dv;
                }
            }else{
                color=vread(bitmap+(wy%height)*width+(wx&255));opaque=color!=0;
            }
            if(sprite_enabled&&(overlay[x]&0x100)&&(!(overlay[x]&0x200)||!opaque))
                color=u8(overlay[x]);
            auto palette=0x3fd00+3*color;
            // Match top.rgb ABGR word (SDL ABGR8888).
            out[y*width+x]=0xff000000u|(u32(vread(palette+2))<<16)|(u32(vread(palette+1))<<8)|vread(palette);
        }
    }
    return out;
}
std::string Machine::console()const{
    std::string out;unsigned mw=video[25]?video[25]:256;
    for(unsigned y=0;y<30;++y){
        std::string row;for(unsigned x=0;x<32;++x){
            auto ch=vread(base(3)+y*mw+x);row+=ch>=32&&ch<127?char(ch):' ';
        }
        while(!row.empty()&&row.back()==' ')row.pop_back();
        out+=row+'\n';
    }
    return out;
}
}
