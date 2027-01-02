#pragma once
#include "cpu.hpp"
#include "sd.hpp"
#include <array>
#include <bitset>
#include <deque>
#include <filesystem>
#include <string>
#include <vector>

namespace mgk {
struct Machine : Bus {
    static constexpr unsigned width=256,height=240,line_cycles=309,lines=262;
    static constexpr unsigned master_hz=8000000;
    static constexpr u32 vram_mask=0x3ffff;
    static constexpr unsigned reu_bits=18,reu_capacity=1u<<reu_bits;
    std::array<u8,0xbf00> ram{};
    std::array<u8,0x20000> rom{};
    std::array<u8,0x40000> vram{};
    std::array<u8,0x36> video{};
    std::array<u64,256> unsupported_reads{},unsupported_writes{};
    Cpu cpu{*this};
    SpiController spi;
    u64 cycles=0, instructions=0, frames=0;
    u8 bank=0,speed=8,mode=0,increment=1,raster_compare=0,legacy_arm=0;
    u32 pointer=0,pending=0,enabled=0;
    bool irq_global=false,nmi_pending=false;
    std::deque<u8> keys;
    struct Timer {u16 reload=0,count=0;u8 control=0;};
    std::array<Timer,4> timers{};
    u32 bench_origin=0,bench_snapshot=0;
    u32 frame_snapshot=0,missed=0,missed_snapshot=0;
    u8 interval=1,phase=0,active_page=0,target_page=0;
    bool flip_pending=false,flip_done=false,flip_override=false;
    unsigned line=0,line_position=0;
    struct AffineScan {
        std::array<u8,15> shadow{},active_cfg{};
        bool active=false,pending=false,disable_pending=false,error=false;
    } scan;

    struct Blitter {
        bool busy=false,fill=false;
        u32 source=0,dest=0;
        u16 width=0,height=0,source_stride=0,dest_stride=0,x=0,y=0;
        u8 value=0;
        unsigned hold=0;
    } blit;
    // REU memory is independent of CPU RAM and VRAM; reset only cancels DMA.
    std::vector<u8> reu_memory=std::vector<u8>(reu_capacity);
    struct Reu {
        u16 host_cfg=0,len_cfg=0;
        u32 offset_cfg=0,geometry_ptr=0;
        u8 video_hi=0,fill=0;
        bool busy=false,done=false,error=false,irq_enable=false,write_phase=false;
        u8 op=0,data=0;
        u32 host=0,offset=0,remaining=0;
        unsigned hold=0;
    } reu;
    // Autonomous REU geometry owns expansion memory but not the CPU/VRAM
    // bus. Generated output is committed on master-clock deadlines.
    struct Geometry {
        enum class Stage {Idle,Generate,Submit,Raster,Present};
        struct Write {u32 address,offset,size,due;};
        Stage stage=Stage::Idle;
        std::vector<Write> writes;
        std::vector<u8> data;
        unsigned elapsed=0,duration=0,next=0;
        bool error=false,auto_raster=false,auto_present=false;
        u32 list_address=0;
        unsigned list_length=0;
        u8 page=0;
        bool busy()const{return stage!=Stage::Idle;}
    } geometry;
    // Direct GDC and REU-backed command lists share the same rasterizer.
    struct Gdc {
        enum class Stage {Setup,Draw,Fetch,PolyFetch,PolyEdge,PolyTest,Divide,Scan,AffineFetch,AffineSetup,AffineAlign,AffineSample,AffineCapture,AffineWrite,AffineDone};
        std::array<u8,8> cfg{},args{};
        struct Affine {
            std::array<u8,64> payload{};
            std::array<std::int64_t,3> edge{},edge_row{},edge_dx{},edge_dy{};
            std::array<bool,3> top_left{};
            u32 src=0,dest_row=0,dest_addr=0;
            unsigned sw=0,sh=0,ss=0,ds=0,left=0,right=0,bottom=0,x=0,y=0,skip_x=0,skip_y=0;
            u8 flags=0,key=0,texel=0;
            std::int64_t row_u=0,row_v=0,u=0,v=0,dux=0,dvx=0,duy=0,dvy=0;
            bool error=false;
        } affine;
        bool busy=false,done=false,error=false,irq_enable=false,active_irq=false;
        bool starting=false,list_mode=false,fetch_latched=false;
        Stage stage=Stage::Setup;
        u32 pc=0;
        unsigned remaining=0,field=0,vertices=0,vi=0,ei=0;
        u8 fetch_byte=0;
        std::array<int,16> vx{},vy{},edge_x{},edge_rem{};
        std::bitset<width> crossings{};
        int scan_min=0,scan_max=0,scan_left=0,scan_right=0,accum=0,next_x=0;
        bool parity=false;
        u8 op=0,color=0;
        u32 base=0;
        int x=0,y=0,tx=0,ty=0,left=0,right=0,top=0,bottom=0;
        int dx=0,dy=0,major=0,ax=0,ay=0;
        unsigned hold=0;
    } gdc;
    // Register-compatible fixed-point MPU; division publishes atomically
    // after 32 master clocks, independently of CPU speed and DMA.
    struct Math {
        u16 a=0,b=0,angle=0,sine=0,cosine=0,remainder=0,next_remainder=0;
        u32 result=0,next_result=0;
        unsigned remaining=0;
        bool error=false,wide=false;
        u8 read(unsigned reg)const;
        void write(unsigned reg,u8 value);
        void advance(unsigned elapsed);
    } math;
    void load_rom(const std::filesystem::path& root);
    void mount_sd(const std::filesystem::path& root,const std::filesystem::path& image={});
    void reset();
    u8 read(u16 address) override;
    void write(u16 address,u8 value) override;
    bool key(u8 code);
    void advance(unsigned master_cycles,bool defer_reu=false,bool defer_math=false);
    void step();
    void run_until(u64 target);
    u32 base(unsigned offset) const;
    std::array<u32,width*height> render() const;
    std::string console() const;
private:
    u8 vread(u32 address)const{return vram[address&vram_mask];}
    // Every guest VRAM writer (including REU DMA) must use this path.
    void vwrite(u32 address,u8 v);
    u64 sprite_enabled=0,sprite_collisions=0;
    std::array<u8,width> sprite_owner{};
    template<class Callback> void sprite_row(unsigned n,unsigned y,Callback&& pixel) const;
    void sprite_groups(unsigned start,unsigned end);
    void advance_raster(unsigned elapsed);
    void increment_pointer(){pointer=(pointer+(increment?increment:256))&vram_mask;}
    void on_line();
    void start_blit(u8 value);
    void advance_blit(unsigned elapsed);
    void blit_pixel();
    void command_gdc(u8 value);
    void finish_gdc(bool error);
    void gdc_cycle(bool grant,bool list_available);
    void gdc_fetch(bool list_available);
    void gdc_setup();
    void gdc_affine_setup();
    void gdc_affine_cycle(bool grant);
    void gdc_affine_next();
    void gdc_line(int x1,int y1,int x2,int y2);
    void gdc_record_done();
    void gdc_polygon(bool grant);
    u8 read_reu(unsigned reg)const;
    void write_reu(unsigned reg,u8 value);
    void reu_cycle(bool grant);
    void finish_reu(bool error);
    bool reu_busy()const{return reu.busy||geometry.busy();}
    void start_geometry(u8 command);
    void advance_geometry(unsigned clocks);
    void service_geometry();
    void finish_geometry(bool error);
    bool reu_video_request()const;
    void advance_devices(unsigned elapsed,bool defer_reu);
};
}
