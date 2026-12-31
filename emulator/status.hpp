#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <string>
#include <string_view>

namespace mgk {
// Host-only overlay: no guest VRAM, timing or framebuffer modifications.
// Measure real-time master-clock pacing and actual new guest frames sent to
// SDL, not the number of virtual VBLANK events or window-expose redraws.
struct StatusRate {
    double percent=0, effective_mhz=0, fps=0;
};
inline StatusRate status_rate(std::uint64_t master_cycles,std::uint64_t presented,
                              double seconds,unsigned master_hz,unsigned selected_mhz){
    if(seconds<=0||!master_hz)return {};
    double ratio=double(master_cycles)/(seconds*master_hz);
    return {100*ratio,selected_mhz*ratio,double(presented)/seconds};
}
inline std::string status_text(unsigned mhz,const StatusRate& rate){
    // Keep even extreme uncapped measurements within the 42-character bar.
    // No normal or uncapped values are artificially capped at 100%.
    char text[64]{};
    auto limit=[](double v,double max){return std::isfinite(v)?std::clamp(v,0.0,max):0.0;};
    std::snprintf(text,sizeof(text),"CPU %uMHZ %.0f%% (%.2fMHZ) | FPS %.1f",
                  mhz,limit(rate.percent,99999),limit(rate.effective_mhz,9999.99),limit(rate.fps,9999.9));
    return text;
}
inline std::string status_initial(unsigned mhz){
    return "CPU "+std::to_string(mhz)+"MHZ --% (--MHZ) | FPS --";
}
constexpr unsigned status_width=256,status_height=12;
constexpr std::uint32_t status_bg=0xff28221d,status_border=0xff57514a,status_fg=0xffe9e5df;
// Compact original 5x7 glyphs, independent of the programmable guest font.
// Each 5-bit row is MSB leftmost.
inline std::array<unsigned,7> status_glyph(char c){
    switch(c){
    case '0':return {14,17,19,21,25,17,14};
    case '1':return {4,12,4,4,4,4,14};
    case '2':return {14,17,1,2,4,8,31};
    case '3':return {30,1,1,14,1,1,30};
    case '4':return {2,6,10,18,31,2,2};
    case '5':return {31,16,16,30,1,1,30};
    case '6':return {6,8,16,30,17,17,14};
    case '7':return {31,1,2,4,8,8,8};
    case '8':return {14,17,17,14,17,17,14};
    case '9':return {14,17,17,15,1,2,12};
    case 'C':return {14,17,16,16,16,17,14};
    case 'P':return {30,17,17,30,16,16,16};
    case 'U':return {17,17,17,17,17,17,14};
    case 'M':return {17,27,21,21,17,17,17};
    case 'H':return {17,17,17,31,17,17,17};
    case 'Z':return {31,1,2,4,8,16,31};
    case 'F':return {31,16,16,30,16,16,16};
    case 'S':return {15,16,16,14,1,1,30};
    case '%':return {25,25,2,4,8,19,19};
    case '.':return {0,0,0,0,0,12,12};
    case '-':return {0,0,0,31,0,0,0};
    case '(':return {2,4,8,8,8,4,2};
    case ')':return {8,4,2,2,2,4,8};
    case '|':return {4,4,4,4,4,4,4};
    default:return {};
    }
}
using StatusPixels=std::array<std::uint32_t,status_width*status_height>;
inline StatusPixels status_pixels(std::string_view text){
    StatusPixels pixels;pixels.fill(status_bg);
    std::fill_n(pixels.begin(),status_width,status_border);
    unsigned x=3;
    for(char c:text){
        if(x+5>status_width-2)break;
        auto glyph=status_glyph(c);
        for(unsigned y=0;y<7;++y)
            for(unsigned col=0;col<5;++col)
                if(glyph[y]&(16u>>col))pixels[(y+3)*status_width+x+col]=status_fg;
        x+=6;
    }
    return pixels;
}
}
