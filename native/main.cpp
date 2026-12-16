#include "Vtop.h"
#include "verilated.h"
#include <chrono>
#include <cstdint>
#include <iostream>
#include <string>
#include <stdexcept>

int main(int argc, char** argv) {
    std::uint64_t cycles = 1000000;
    try {
        for (int i = 1; i < argc; ++i) {
            std::string arg = argv[i];
            if (arg == "--headless" || arg == "--benchmark") continue;
            if (arg == "--cycles" && i+1 < argc) {
                std::string value = argv[++i];
                std::size_t pos = 0;
                if (value.empty() || value.find_first_not_of("0123456789") != std::string::npos)
                    throw std::invalid_argument("invalid cycle count");
                cycles = std::stoull(value, &pos);
                if (!cycles || pos != value.size()) throw std::invalid_argument("invalid cycle count");
            } else if (arg == "--help") {
                std::cout << "mgk1 [--headless] [--benchmark] [--cycles N]\n";
                return 0;
            } else throw std::invalid_argument("unknown or incomplete argument: " + arg);
        }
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
    machine.reset = 0;
    std::uint64_t frames = 0, lines = 0, completed = 0;
    auto vs = machine.vsync;
    auto hs = machine.hsync;
    const auto start = std::chrono::steady_clock::now();
    while (completed < cycles && !context.gotFinish()) {
        tick();
        ++completed;
        if (vs && !machine.vsync) ++frames;
        if (hs && !machine.hsync) ++lines;
        vs = machine.vsync;
        hs = machine.hsync;
    }
    const double seconds = std::chrono::duration<double>(
        std::chrono::steady_clock::now() - start).count();
    machine.final();
    std::cout << "Master cycles: " << completed << "\n"
              << "Seconds: " << seconds << "\n"
              << "Master cycles/s: " << (seconds > 0 ? completed / seconds : 0) << "\n"
              << "VSYNC falling edges: " << frames << "\n"
              << "HSYNC falling edges: " << lines << "\n";
    return completed == cycles ? 0 : 1;
}
