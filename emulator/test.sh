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
    build/emulator/mgk1-emu-headless --cycles 30000000 \
        --script emulator/bitmap-workload.txt --ppm build/emulator/bitmap.ppm
    python3 - <<'PY_BITMAP'
from pathlib import Path
header, data = Path("build/emulator/bitmap.ppm").read_bytes().split(b"255\n", 1)
assert header == b"P6\n256 240\n" and len(data) == 256 * 240 * 3
lit = sum(any(data[i:i+3]) for i in range(0, len(data), 3))
assert lit > 10000, f"Bitmap regression too few nonblack pixels: {lit}"
print(f"Saved bitmap framebuffer: PASS ({lit} nonblack pixels)")
PY_BITMAP
    if [[ "${HEADLESS_ONLY:-0}" != 1 ]]; then
        # Explicit test-only backend, independent of the SSH/XQuartz session.
        SDL_VIDEODRIVER=dummy build/emulator/mgk1-emu --volatile-sd \
            --cycles 6000000 --type 'PRINT 2+2'
        SDL_VIDEODRIVER=dummy build/emulator/mgk1-emu --volatile-sd \
            --cycles 8000000 --type 'POKE 49133,4'
        # A 62 ms simulated SDL presentation models the reported ~16 FPS
        # XQuartz connection. CPU time must catch up; only host frames drop.
        MGK1_TEST_PRESENT_DELAY_MS=62 SDL_VIDEODRIVER=dummy \
            build/emulator/mgk1-emu --volatile-sd --cycles 16000000 --type 'PRINT 2+2'
    fi
} 2>&1 | tee build/results.txt
# Assert that the unmodified disk-loaded BASIC workload really completed.
grep -q '^PASS 17  FAIL 0$' build/results.txt
grep -q '^Unmodified GRAPHICS/GDC.BAS radial-line render and key exit: PASS' build/results.txt
grep -q '^Saved bitmap framebuffer: PASS' build/results.txt
if [[ "${HEADLESS_ONLY:-0}" != 1 ]]; then
    grep -Eq '^SDL status updates: [1-9][0-9]*$' build/results.txt
    grep -Eq '^SDL status: CPU 8MHZ [0-9]+% .* FPS [0-9]+\.[0-9]+$' build/results.txt
    grep -Eq '^SDL status: CPU 4MHZ [0-9]+% .* FPS [0-9]+\.[0-9]+$' build/results.txt
    python3 - <<'PY_PACING' | tee -a build/results.txt
from pathlib import Path
import re
slow = Path("build/results.txt").read_text().split("SDL simulated present delay: 62 ms", 1)[1]
m = re.search(r"SDL status: CPU 8MHZ (\d+)% .* FPS ([0-9.]+)", slow)
skipped = re.search(r"SDL skipped guest frames: (\d+)", slow)
assert m and skipped, "slow-display timing diagnostics missing"
speed, fps, drops = int(m[1]), float(m[2]), int(skipped[1])
assert 85 <= speed <= 115 and 0 < fps <= 20 and drops > 0, (speed, fps, drops)
print(f"Slow SDL display pacing: PASS ({speed}% CPU speed, {fps} FPS, {drops} frame drops)")
PY_PACING
fi
