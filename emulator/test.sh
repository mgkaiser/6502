#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
# Keep the same retrieval location as the previous Verilator benchmarks.
{
    echo "MGK-1 native emulator initial smoke / functional benchmark"
    git rev-parse HEAD 2>/dev/null || true
    "${CXX:-c++}" --version | sed -n '1p'
    make -C emulator -j2 all test
    build/emulator/tests .
    build/emulator/mgk1-emu --headless --benchmark --cycles 65000000 --type 'PRINT 2+2' --ppm build/emulator/screen.ppm
} 2>&1 | tee build/results.txt
