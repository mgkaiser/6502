#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
# Same stable SCP retrieval location as the Verilator benchmarks.
# Set HEADLESS_ONLY=1 on a machine without SDL2 dev headers.
{
    echo "MGK-1 native emulator SD / BASIC / SDL smoke and functional benchmark"
    git rev-parse HEAD 2>/dev/null || true
    python3 scripts/check_programmers_reference.py
    "${CXX:-c++}" --version | sed -n '1p'
    if [[ "${HEADLESS_ONLY:-0}" == 1 ]]; then
        make -C emulator -j2 headless test
    else
        make -C emulator -j2 all test
    fi
    build/emulator/tests .
    build/emulator/mgk1-emu-headless --headless --benchmark --cycles 65000000 \
        --script emulator/disk-workload.txt --ppm build/emulator/screen.ppm
    if [[ "${HEADLESS_ONLY:-0}" != 1 ]]; then
        # Explicit test-only backend, independent of the SSH/XQuartz session.
        SDL_VIDEODRIVER=dummy build/emulator/mgk1-emu --volatile-sd \
            --cycles 2000000 --type 'PRINT 2+2'
    fi
} 2>&1 | tee build/results.txt
# Assert that the unmodified disk-loaded BASIC workload really completed.
grep -q '^PASS 17  FAIL 0$' build/results.txt
