#pragma once
#include "machine.hpp"
#include <csignal>
#include <deque>
#include <string>
#include <vector>

namespace mgk {
struct Options {
    bool headless=false,uncapped=false,trace=false,volatile_sd=false;
    u64 limit=0,key_delay=10000,type_at=1000000;
    std::filesystem::path root,sd_image,script,ppm;
    std::string command;
};
extern volatile std::sig_atomic_t interrupted;
struct InputSchedule {
    std::vector<std::pair<u64,std::string>> events;
    std::deque<u8> scripted;
    std::size_t next_event=0,delivered=0;
    u64 next_key=0,delay=10000;
    explicit InputSchedule(const Options& options);
    void feed(Machine& m);
    bool complete() const {return next_event==events.size()&&scripted.empty();}
};
void trace_cpu(const Machine& m);
#ifndef MGK_HEADLESS_ONLY
void run_interactive(Machine& m,const Options& options,InputSchedule& schedule);
#endif
}
