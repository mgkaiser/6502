#pragma once
#include "cpu.hpp"
#include "../common/sd_image.hpp"
#include <array>
#include <filesystem>
#include <vector>

namespace mgk {
// Byte-level SDHC SPI card and MGK register-level SPI controller. The
// firmware still executes its real FAT16 code; no host directory shortcuts.
class SdCard {
public:
    static constexpr std::size_t sector_size=512, sector_count=8192;
    static constexpr std::size_t image_size=sector_size*sector_count;
    void mount(const std::filesystem::path& preload,
               const std::filesystem::path& image={});
    void flush();
    void select(bool selected);
    u8 exchange(u8 tx);
    u64 sectors_read() const { return reads_; }
    u64 sectors_written() const { return writes_; }
    bool mounted() const { return !storage_.empty(); }
private:
    enum class State { command,response,ifcond,ocr,read_response,read_data,read_crc,
                       write_response,write_token,write_data,write_crc,write_result };
    State state_=State::command;
    std::vector<u8> storage_;
    SdImage image_;
    bool selected_=false,idle_=true,app_=false,dirty_=false;
    std::array<u8,6> command_{};
    std::array<u8,sector_size> write_buffer_{};
    unsigned command_size_=0,pos_=0;
    std::size_t offset_=0;
    u8 response_=0xff;
    u64 reads_=0,writes_=0;
    void dispatch();
    void init_preload(const std::filesystem::path& preload);
};

struct SpiController {
    SdCard card;
    bool selected=false,slow=true;
    unsigned remaining=0;
    u8 tx=0,result=0xff;
    void reset();
    u8 status() const { return u8((remaining?128:0)|(slow?2:0)|(selected?1:0)); }
    void control(u8 v);
    void send(u8 v);
    void advance(unsigned elapsed);
};
}
