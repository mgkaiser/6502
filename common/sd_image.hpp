#pragma once
#include <chrono>
#include <cstdint>
#include <filesystem>
#include <fstream>
#include <stdexcept>
#include <string>
#include <vector>
#include <cerrno>
#include <cstring>
#include <fcntl.h>
#include <sys/file.h>
#include <unistd.h>

namespace mgk {
inline constexpr std::size_t sd_image_size=4194304;
inline const std::filesystem::path default_sd_image="build/sdcard.img";

// Shared raw FAT16 image, not a host filesystem abstraction. Hold a
// separate advisory lock for the life of the writer, including while
// atomically replacing the image inode. Do not unlink the lock file.
class SdImage {
    std::filesystem::path path_;
    int lock_fd_=-1;
    void unlock(){if(lock_fd_>=0){::close(lock_fd_);lock_fd_=-1;}}
public:
    SdImage()=default;
    SdImage(const SdImage&)=delete;
    SdImage& operator=(const SdImage&)=delete;
    ~SdImage(){unlock();}
    bool persistent()const{return lock_fd_>=0;}
    const std::filesystem::path& path()const{return path_;}
    // If the file does not exist, keep the caller's exact RTL-preloaded
    // bytes and create it; otherwise replace them with the saved card.
    void open(const std::filesystem::path& path,std::vector<std::uint8_t>& bytes){
        if(bytes.size()!=sd_image_size)throw std::runtime_error("SD seed must be exactly 4 MiB");
        unlock();path_.clear();
        if(path.empty())return;
        path_=std::filesystem::weakly_canonical(path);
        if(!path_.parent_path().empty())std::filesystem::create_directories(path_.parent_path());
        auto lockpath=path_;lockpath+=".lock";
        lock_fd_=::open(lockpath.c_str(),O_CREAT|O_RDWR|O_CLOEXEC,0600);
        if(lock_fd_<0)throw std::runtime_error("Cannot open SD lock "+lockpath.string()+": "+std::strerror(errno));
        if(::flock(lock_fd_,LOCK_EX|LOCK_NB)!=0){
            auto error=errno;unlock();
            if(error==EWOULDBLOCK||error==EAGAIN)
                throw std::runtime_error("SD image in use by another emulator or simulator: "+path_.string());
            throw std::runtime_error("Cannot lock SD image "+path_.string()+": "+std::strerror(error));
        }
        try{
            if(std::filesystem::exists(path_)){
                if(std::filesystem::file_size(path_)!=sd_image_size)
                    throw std::runtime_error("SD image must be exactly 4 MiB: "+path_.string());
                std::ifstream in(path_,std::ios::binary);
                if(!in.read(reinterpret_cast<char*>(bytes.data()),bytes.size()))
                    throw std::runtime_error("Cannot read SD image "+path_.string());
            }else save(bytes);
        }catch(...){unlock();throw;}
    }
    void save(const std::vector<std::uint8_t>& bytes)const{
        if(!persistent())return;
        if(bytes.size()!=sd_image_size)throw std::runtime_error("Invalid SD image length");
        auto tmp=path_;tmp+=".tmp."+std::to_string(::getpid())+"."+std::to_string(std::chrono::steady_clock::now().time_since_epoch().count());
        try{
            std::ofstream out(tmp,std::ios::binary|std::ios::trunc);
            out.write(reinterpret_cast<const char*>(bytes.data()),bytes.size());out.close();
            if(!out)throw std::runtime_error("Cannot write SD image "+tmp.string());
            std::filesystem::rename(tmp,path_);
        }catch(...){std::error_code ignored;std::filesystem::remove(tmp,ignored);throw;}
    }
};
}
