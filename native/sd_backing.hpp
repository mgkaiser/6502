#pragma once
#include "../common/sd_image.hpp"
#include <algorithm>
#include <chrono>
#include <iostream>

// Verilator adapter: the actual SPI card RTL still serves every guest
// read/write. Only the simulator's existing backing array is loaded/saved.
// Template permits testing the exact adapter without a Verilator build.
namespace mgk {
template<class Storage> class RtlSdBacking {
    Storage& storage_;
    SdImage image_;
    std::vector<std::uint8_t> previous_;
    std::chrono::steady_clock::time_point last_=std::chrono::steady_clock::now();
public:
    explicit RtlSdBacking(Storage& storage):storage_(storage){}
    void open(const std::filesystem::path& path){
        if(path.empty())return;
        previous_.resize(sd_image_size);
        for(std::size_t i=0;i<sd_image_size;++i)previous_[i]=storage_[i];
        image_.open(path,previous_);
        for(std::size_t i=0;i<sd_image_size;++i)storage_[i]=previous_[i];
        std::cout<<"SD card: "<<image_.path()<<'\n';
    }
    void flush(){
        if(!image_.persistent())return;
        bool changed=false;
        for(std::size_t i=0;i<sd_image_size;++i)
            if(previous_[i]!=storage_[i]){changed=true;break;}
        if(!changed)return;
        // Save only changed images; the simulator remains the owner of
        // every SPI timing and data update. Call outside the model clock.
        std::vector<std::uint8_t> current(sd_image_size);
        for(std::size_t i=0;i<sd_image_size;++i)current[i]=storage_[i];
        image_.save(current);previous_=std::move(current);
    }
    void checkpoint(){
        if(!image_.persistent())return;
        auto now=std::chrono::steady_clock::now();
        if(now-last_>=std::chrono::seconds(1)){flush();last_=now;}
    }
};
}
