#include "Vtop.h"
#include "Vtop___024root.h"
#include "verilated.h"
#include "sd_backing.hpp"
#include <chrono>
#include <cstdint>
#include <iostream>
#include <string>
#include <stdexcept>

int main(int argc, char** argv) {
    std::uint64_t cycles = 1000000;
    bool diagnose = false, volatile_sd=false;
    std::filesystem::path sd_image;
    try {
        for (int i = 1; i < argc; ++i) {
            std::string arg = argv[i];
            if (arg == "--diagnose") {
#ifdef MGK1_NO_DIAGNOSTICS
                throw std::invalid_argument("diagnostics disabled at build time");
#else
                diagnose = true; continue;
#endif
            }
            if (arg == "--headless" || arg == "--benchmark") continue;
            if (arg == "--volatile-sd") { volatile_sd=true; continue; }
            if (arg == "--sd-image" && i+1 < argc) { sd_image=argv[++i]; continue; }
            if (arg == "--cycles" && i+1 < argc) {
                std::string value = argv[++i];
                std::size_t pos = 0;
                if (value.empty() || value.find_first_not_of("0123456789") != std::string::npos)
                    throw std::invalid_argument("invalid cycle count");
                cycles = std::stoull(value, &pos);
                if (!cycles || pos != value.size()) throw std::invalid_argument("invalid cycle count");
            } else if (arg == "--help") {
                std::cout << "mgk1 [--headless] [--benchmark] [--cycles N] [--sd-image FILE|--volatile-sd]\n";
                return 0;
            } else throw std::invalid_argument("unknown or incomplete argument: " + arg);
        }
        if(volatile_sd&&!sd_image.empty())throw std::invalid_argument("Use only one of --sd-image or --volatile-sd");
    } catch (const std::exception& e) {
        std::cerr << e.what() << '\n';
        return 2;
    }
    VerilatedContext context;
    context.commandArgs(argc, argv);
    Vtop machine{&context};
    auto tick = [&]() {
        machine.clk = 0;
        machine.eval();
        context.timeInc(1);
        machine.clk = 1;
        machine.eval();
        context.timeInc(1);
    };
    machine.keycode = 0;
    machine.reset = 1;
    for (int i = 0; i < 100; ++i) tick();
    // Reset/initial blocks must finish before replacing the preloaded card.
    mgk::RtlSdBacking sd(machine.rootp->top__DOT__card__DOT__storage);
    try{sd.open(sd_image);}catch(const std::exception& e){std::cerr<<e.what()<<'\n';machine.final();return 2;}
    machine.reset = 0;
    std::uint64_t frames = 0, lines = 0, completed = 0;
    auto vs = machine.vsync;
    auto hs = machine.hsync;
    std::uint64_t lit=0, ready_cycles=0, cpu_ticks=0;
    const auto start = std::chrono::steady_clock::now();
    while (completed < cycles && !context.gotFinish()) {
        tick();
        ++completed;
#ifndef MGK1_NO_DIAGNOSTICS
        if (diagnose) {
            auto* root = machine.rootp;
            lit += (machine.rgb & 0xffffffu) != 0;
            ready_cycles += root->top__DOT__ready != 0;
            cpu_ticks += root->top__DOT__cpu_tick != 0;
            if (completed <= 32 || completed % 100000 == 0)
                std::cout << "cycle " << completed << " PC=$" << std::hex << root->top__DOT__cpu__DOT__PC << " bus=$" << root->top__DOT__addr_bus << " bank=" << unsigned(root->top__DOT__rom_bank) << std::dec << " ready=" << unsigned(root->top__DOT__ready) << " tick=" << unsigned(root->top__DOT__cpu_tick) << "\n";
        }
#endif
        if (vs && !machine.vsync) ++frames;
        if (hs && !machine.hsync) ++lines;
        vs = machine.vsync;
        hs = machine.hsync;
    }
    const double seconds = std::chrono::duration<double>(
        std::chrono::steady_clock::now() - start).count();
    if (diagnose) std::cout << "Nonblack samples: " << lit << "\\nReady cycles: " << ready_cycles << "\\nCPU ticks: " << cpu_ticks << "\n";
    try{sd.flush();}catch(const std::exception& e){std::cerr<<e.what()<<'\n';machine.final();return 2;}
    machine.final();
    std::cout << "Master cycles: " << completed << "\n"
              << "Seconds: " << seconds << "\n"
              << "Master cycles/s: " << (seconds > 0 ? completed / seconds : 0) << "\n"
              << "VSYNC falling edges: " << frames << "\n"
              << "HSYNC falling edges: " << lines << "\n";
    return completed == cycles ? 0 : 1;
}

