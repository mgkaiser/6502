#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
{
    echo "MGK-1 board-facing FPGA firmware / SPI / differential regression (isolated SD cards)"
    git rev-parse HEAD 2>/dev/null || true
    verilator --version
    cmake -S native -B build/native-fpga -DCMAKE_BUILD_TYPE=Release -DMGK1_FPGA_DIFFERENTIAL=ON
    cmake --build build/native-fpga --target mgk1-fpga-differential -j "${JOBS:-2}"
    if [[ $# == 0 ]]; then
        # Establish board boot/SPI/card handoff before long graphics workloads.
        build/native-fpga/mgk1-fpga-differential --boot-only
        build/native-fpga/mgk1-fpga-differential
    else
        build/native-fpga/mgk1-fpga-differential "$@"
    fi
} 2>&1 | tee build/results.txt
