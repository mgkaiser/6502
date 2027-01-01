#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
{
    echo "MGK-1 cross-engine guest regression (isolated SD cards)"
    git rev-parse HEAD 2>/dev/null || true
    verilator --version
    cmake -S native -B build/native-differential -DCMAKE_BUILD_TYPE=Release -DMGK1_DIFFERENTIAL=ON
    cmake --build build/native-differential --target mgk1-differential -j "${JOBS:-2}"
    build/native-differential/mgk1-differential "$@"
} 2>&1 | tee build/results.txt
