#include "sd.hpp"
#include <algorithm>
#include <chrono>
#include <fstream>
#include <regex>
#include <stdexcept>

namespace mgk {
void SdCard::init_preload(const std::filesystem::path& preload){
    // Match the initial sector and FAT entries in sd_card_sim.v, then overlay
    // the generated sparse assignments (same TESTS and GRAPHICS file bytes).
    storage_.assign(image_size,0);
    const std::pair<unsigned,u8> initial[]={
        {0,0xeb},{1,0x3c},{2,0x90},{12,2},{13,1},{14,1},{16,2},
        {18,2},{20,32},{21,0xf8},{22,32},{24,32},{26,64},{38,0x29},
        {510,0x55},{511,0xaa},{512,0xf8},{513,0xff},{514,0xff},{515,0xff},
        {16896,0xf8},{16897,0xff},{16898,0xff},{16899,0xff}
    };
    for(auto [address,value]:initial)storage_[address]=value;
    std::ifstream in(preload);
    if(!in)throw std::runtime_error("Cannot open SD preload "+preload.string());
    const std::regex entry(R"(^\s*storage\[([0-9]+)\]\s*=\s*8'h([0-9a-fA-F]{1,2});\s*$)");
    std::smatch m;std::string line;unsigned count=0;
    while(std::getline(in,line)){
        auto start=line.find_first_not_of(" \t\r");
        if(start==std::string::npos||line.compare(start,2,"//")==0)continue;
        if(!std::regex_match(line,m,entry))throw std::runtime_error("Invalid SD preload assignment: "+line);
        auto address=std::stoull(m[1]);if(address>=image_size)throw std::runtime_error("SD preload address out of range");
        storage_[address]=u8(std::stoul(m[2],nullptr,16));++count;
    }
    if(!count)throw std::runtime_error("Empty SD preload: "+preload.string());
}
void SdCard::mount(const std::filesystem::path& preload,const std::filesystem::path& image){
    // A remount must not discard an outstanding write.
    flush();dirty_=false;reads_=writes_=0;
    selected_=false;idle_=true;app_=false;state_=State::command;command_size_=pos_=0;
    init_preload(preload);
    image_.open(image,storage_);
}
void SdCard::flush(){
    if(!dirty_)return;
    image_.save(storage_);dirty_=false;
}
void SdCard::select(bool selected){
    if(selected_==selected)return;
    selected_=selected;
    if(!selected_){state_=State::command;command_size_=pos_=0;}
}
void SdCard::dispatch(){
    auto cmd=command_[0]&63;
    u32 arg=(u32(command_[1])<<24)|(u32(command_[2])<<16)|(u32(command_[3])<<8)|command_[4];
    response_=idle_?1:0;pos_=0;state_=State::response;
    switch(cmd){
    case 0:idle_=true;app_=false;response_=1;break;
    case 8:state_=State::ifcond;break;
    case 55:app_=true;break;
    case 41:if(app_){idle_=false;response_=0;}else response_=4;app_=false;break;
    case 58:state_=State::ocr;break;
    case 16:break;
    case 17:case 24:
        if(idle_||arg>=sector_count||!mounted())response_=0x20;
        else{offset_=std::size_t(arg)*sector_size;state_=cmd==17?State::read_response:State::write_response;}
        break;
    default:response_=4;break;
    }
}
u8 SdCard::exchange(u8 tx){
    if(!selected_||!mounted())return 0xff;
    switch(state_){
    case State::command:
        if(command_size_||((tx&0xc0)==0x40)){
            command_[command_size_++]=tx;
            if(command_size_==command_.size()){command_size_=0;dispatch();}
        }
        return 0xff;
    case State::response:state_=State::command;return response_;
    case State::ifcond:{
        const u8 bytes[]={response_,0,0,1,0xaa};
        auto ret=bytes[pos_++];if(pos_==5)state_=State::command;return ret;}
    case State::ocr:{
        const u8 bytes[]={response_,0xc0,0xff,0x80,0};
        auto ret=bytes[pos_++];if(pos_==5)state_=State::command;return ret;}
    case State::read_response:state_=State::read_data;pos_=0;return response_;
    case State::read_data:
        if(pos_++==0)return 0xfe;
        {auto ret=storage_[offset_+pos_-2];
        if(pos_==sector_size+1){state_=State::read_crc;pos_=0;++reads_;}return ret;}
    case State::read_crc:if(++pos_==2)state_=State::command;return 0xff;
    case State::write_response:state_=State::write_token;return response_;
    case State::write_token:if(tx==0xfe){state_=State::write_data;pos_=0;}return 0xff;
    case State::write_data:
        write_buffer_[pos_++]=tx;if(pos_==sector_size){state_=State::write_crc;pos_=0;}return 0xff;
    case State::write_crc:
        if(++pos_==2){
            // Commit complete blocks only. The RTL writes byte by byte; this
            // avoids persisting an incomplete block after interrupted input.
            std::copy(write_buffer_.begin(),write_buffer_.end(),storage_.begin()+offset_);
            dirty_=true;++writes_;state_=State::write_result;
        }
        return 0xff;
    case State::write_result:state_=State::command;return 5;
    }
    return 0xff;
}
void SpiController::reset(){
    selected=false;slow=true;remaining=0;tx=0;result=0xff;card.select(false);
}
void SpiController::control(u8 v){
    if(remaining)return;
    selected=v&1;slow=v&2;card.select(selected);
}
void SpiController::send(u8 v){
    if(remaining)return;
    tx=v;remaining=slow?256:16;
}
void SpiController::advance(unsigned elapsed){
    if(!remaining)return;
    if(elapsed<remaining){remaining-=elapsed;return;}
    remaining=0;result=card.exchange(tx);
}
}
