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
    python3 scripts/check_basic_reference.py
    "${CXX:-c++}" --version | sed -n '1p'
    if [[ "${HEADLESS_ONLY:-0}" == 1 ]]; then
        make -C emulator -j2 headless test
    else
        make -C emulator -j2 all test
    fi
    build/emulator/tests .
    python3 GRAPHICS/build_affine_demo.py --check
    python3 GRAPHICS/build_affine_scene_demo.py --check
    python3 tests/affine_triangle_vectors.py --check
    python3 tests/test_affine_scenes.py
    python3 tests/test_affine_install.py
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
    build/emulator/mgk1-emu-headless --cycles 15000000 \
        --script emulator/list-workload.txt --ppm build/emulator/list.ppm
    python3 - <<'PY_LIST'
from pathlib import Path
from collections import Counter
header, data = Path("build/emulator/list.ppm").read_bytes().split(b"255\n", 1)
assert header == b"P6\n256 240\n" and len(data) == 256 * 240 * 3
colors = Counter(zip(data[::3], data[1::3], data[2::3]))
assert sorted(colors.values()) == [15548, 18240, 27652] and colors[(0,0,0)] == 18240, colors
print("Saved GDC list framebuffer: PASS (43200 nonblack pixels, 15548 triangle pixels)")
PY_LIST
    build/emulator/mgk1-emu-headless --cycles 20000000 \
        --script emulator/cube-workload.txt --ppm build/emulator/cube.ppm
    python3 - <<'PY_CUBE'
from pathlib import Path
header, data = Path("build/emulator/cube.ppm").read_bytes().split(b"255\n", 1)
assert header == b"P6\n256 240\n" and len(data) == 256 * 240 * 3
lit = sum(any(data[i:i+3]) for i in range(0, len(data), 3))
assert lit > 1000, f"Cube too few nonblack pixels: {lit}"
print(f"Saved CUBELIVE framebuffer: PASS ({lit} nonblack pixels)")
PY_CUBE
    build/emulator/mgk1-emu-headless --cycles 12000000 \
        --script emulator/camera-workload.txt --ppm build/emulator/camera.ppm
    python3 - <<'PY_CAMERA'
from pathlib import Path
from collections import Counter
header, data = Path("build/emulator/camera.ppm").read_bytes().split(b"255\n", 1)
assert header == b"P6\n256 240\n" and len(data) == 256 * 240 * 3
colors = Counter(zip(data[::3], data[1::3], data[2::3]))
lit = 256 * 240 - colors[(0,0,0)]
assert lit > 1000 and len(colors) >= 3, colors
print(f"Saved CAMERA framebuffer: PASS ({lit} nonblack pixels, {len(colors)-1} nonblack colors)")
PY_CAMERA
    build/emulator/mgk1-emu-headless --cycles 30000000 \
        --script emulator/sprite-workload.txt --ppm build/emulator/sprites.ppm
    python3 - <<'PY_SPRITES'
from pathlib import Path
header, data = Path("build/emulator/sprites.ppm").read_bytes().split(b"255\n", 1)
assert header == b"P6\n256 240\n" and len(data) == 256 * 240 * 3
for y in (40, 80, 120, 160):
    offset = (y * 256 + 240) * 3
    assert data[offset:offset+3] == bytes([255]*3), f"Missing sprite at (240,{y})"
print("Saved sprite framebuffer: PASS (four white sprites at their target positions)")
PY_SPRITES
    build/emulator/mgk1-emu-headless --cycles 65000000 \
        --script emulator/dma-workload.txt --ppm build/emulator/dma.ppm
    python3 - <<'PY_DMA'
from pathlib import Path
header, data = Path("build/emulator/dma.ppm").read_bytes().split(b"255\n", 1)
assert header == b"P6\n256 240\n" and len(data) == 256 * 240 * 3
colors = set(zip(data[::3], data[1::3], data[2::3]))
lit = sum(any(data[i:i+3]) for i in range(0, len(data), 3))
assert lit > 40000 and len(colors) >= 16, (lit, len(colors))
print(f"Saved REU slideshow framebuffer: PASS ({lit} nonblack pixels, {len(colors)} colors)")
PY_DMA
    if [[ "${HEADLESS_ONLY:-0}" != 1 ]]; then
        # Explicit test-only backend, independent of the SSH/XQuartz session.
        SDL_VIDEODRIVER=dummy build/emulator/mgk1-emu --volatile-sd \
            --cycles 6000000 --type 'PRINT 2+2'
        SDL_VIDEODRIVER=dummy build/emulator/mgk1-emu --volatile-sd \
            --cycles 8000000 --type 'POKE 49133,4'
        echo "SDL GDC list workload:"
        SDL_VIDEODRIVER=dummy build/emulator/mgk1-emu --volatile-sd \
            --cycles 15000000 --script emulator/list-workload.txt \
            --ppm build/emulator/list-sdl.ppm
        cmp build/emulator/list.ppm build/emulator/list-sdl.ppm
        echo "SDL GDC list framebuffer agrees with headless: PASS"
        echo "SDL CUBELIVE workload:"
        SDL_VIDEODRIVER=dummy build/emulator/mgk1-emu --volatile-sd \
            --cycles 20000000 --script emulator/cube-workload.txt \
            --ppm build/emulator/cube-sdl.ppm
        cmp build/emulator/cube.ppm build/emulator/cube-sdl.ppm
        echo "SDL CUBELIVE framebuffer agrees with headless: PASS"
        echo "SDL CAMERA workload:"
        SDL_VIDEODRIVER=dummy build/emulator/mgk1-emu --volatile-sd \
            --cycles 12000000 --script emulator/camera-workload.txt \
            --ppm build/emulator/camera-sdl.ppm
        cmp build/emulator/camera.ppm build/emulator/camera-sdl.ppm
        echo "SDL CAMERA framebuffer agrees with headless: PASS"
        echo "SDL active sprite workload:"
        SDL_VIDEODRIVER=dummy build/emulator/mgk1-emu --volatile-sd \
            --cycles 30000000 --script emulator/sprite-workload.txt \
            --ppm build/emulator/sprites-sdl.ppm
        cmp build/emulator/sprites.ppm build/emulator/sprites-sdl.ppm
        echo "SDL sprite framebuffer agrees with headless: PASS"
        echo "SDL active REU slideshow:"
        SDL_VIDEODRIVER=dummy build/emulator/mgk1-emu --volatile-sd \
            --cycles 65000000 --script emulator/dma-workload.txt \
            --ppm build/emulator/dma-sdl.ppm
        cmp build/emulator/dma.ppm build/emulator/dma-sdl.ppm
        echo "SDL REU slideshow framebuffer agrees with headless: PASS"
        # A 62 ms simulated SDL presentation models the reported ~16 FPS
        # XQuartz connection. CPU time must catch up; only host frames drop.
        MGK1_TEST_PRESENT_DELAY_MS=62 SDL_VIDEODRIVER=dummy \
            build/emulator/mgk1-emu --volatile-sd --cycles 16000000 --type 'PRINT 2+2'
    fi
} 2>&1 | tee build/results.txt
# Assert that the unmodified disk-loaded BASIC workload really completed.
grep -q '^PASS 17  FAIL 0$' build/results.txt
grep -q '^Math MPU: .*: PASS' build/results.txt
grep -q '^Unmodified GRAPHICS/MATHHW.BAS: PASS 6 FAIL 0' build/results.txt
grep -q '^Unmodified GRAPHICS/DIVHW.BAS: PASS 5 FAIL 0' build/results.txt
grep -q '^Published KERNAL MATH_EXEC/TRIG, signed wide quotient/remainder and error handling: PASS' build/results.txt
grep -q '^Unmodified GRAPHICS/GEOTEST.PRG: PASS all 8 CPU-side geometry stages' build/results.txt
grep -q '^Unmodified GRAPHICS/MATHBEN.PRG: PASS multiply/divide/trig benchmark' build/results.txt
grep -q '^Unmodified GRAPHICS/CUBELIVE.PRG: PASS math-driven 3D animation and Escape exit' build/results.txt
grep -q '^REU geometry: .*: PASS' build/results.txt
grep -q '^Unmodified GRAPHICS/CAMERA.PRG: PASS automatic scene render, scheduled flip, pause/zoom/reset and Escape exit' build/results.txt
grep -q '^Saved CAMERA framebuffer: PASS' build/results.txt
grep -q '^Unmodified GRAPHICS/GDC.BAS radial-line render and key exit: PASS' build/results.txt
grep -q '^Saved bitmap framebuffer: PASS' build/results.txt
grep -q '^Unmodified TESTS/LIST.BAS: PASS 5  FAIL 0' build/results.txt
grep -q '^Published KERNAL GDC SUBMIT/WAIT/STATUS list: PASS' build/results.txt
grep -q '^Unmodified GRAPHICS/GDCLIST.BAS rectangle/triangle render and key exit: PASS' build/results.txt
grep -q '^Saved GDC list framebuffer: PASS' build/results.txt
grep -q '^Saved CUBELIVE framebuffer: PASS' build/results.txt
grep -q '^Unmodified GRAPHICS/SPACE.BAS movement, animation, pixel render and key exit: PASS' build/results.txt
grep -q '^Saved sprite framebuffer: PASS' build/results.txt
grep -q '^Unmodified TESTS/REU.BAS: PASS 10  FAIL 0' build/results.txt
grep -q '^Published KERNAL DMA START/WAIT/STATUS/SIZE, VRAM round trip: PASS' build/results.txt
grep -q '^Unmodified GRAPHICS/DMASHOW.BAS four REU pages, playback, key exit, palette restore: PASS' build/results.txt
grep -q '^Saved REU slideshow framebuffer: PASS' build/results.txt
if [[ "${HEADLESS_ONLY:-0}" != 1 ]]; then
    grep -q '^SDL GDC list framebuffer agrees with headless: PASS' build/results.txt
    grep -q '^SDL CUBELIVE framebuffer agrees with headless: PASS' build/results.txt
    grep -q '^SDL CAMERA framebuffer agrees with headless: PASS' build/results.txt
    grep -q '^SDL sprite framebuffer agrees with headless: PASS' build/results.txt
    grep -q '^SDL REU slideshow framebuffer agrees with headless: PASS' build/results.txt
    grep -Eq '^SDL status updates: [1-9][0-9]*$' build/results.txt
    grep -Eq '^SDL status: CPU 8MHZ [0-9]+% .* FPS [0-9]+\.[0-9]+$' build/results.txt
    grep -Eq '^SDL status: CPU 4MHZ [0-9]+% .* FPS [0-9]+\.[0-9]+$' build/results.txt
    python3 - <<'PY_PACING' | tee -a build/results.txt
from pathlib import Path
import re
log = Path("build/results.txt").read_text()
gdc = log.split("SDL GDC list workload:", 1)[1].split("SDL GDC list framebuffer agrees", 1)[0]
rate = re.search(r"SDL status: CPU 8MHZ (\d+)% .* FPS ([0-9.]+)", gdc)
assert rate and 85 <= int(rate[1]) <= 115 and float(rate[2]) > 0, "GDC list pacing"
print(f"SDL GDC list pacing: PASS ({rate[1]}% CPU speed, {rate[2]} FPS)")
cube = log.split("SDL CUBELIVE workload:", 1)[1].split("SDL CUBELIVE framebuffer agrees", 1)[0]
rate = re.search(r"SDL status: CPU 8MHZ (\d+)% .* FPS ([0-9.]+)", cube)
assert rate and 85 <= int(rate[1]) <= 115 and float(rate[2]) > 0, "CUBELIVE pacing"
print(f"SDL CUBELIVE pacing: PASS ({rate[1]}% CPU speed, {rate[2]} FPS)")
camera = log.split("SDL CAMERA workload:", 1)[1].split("SDL CAMERA framebuffer agrees", 1)[0]
rate = re.search(r"SDL status: CPU 8MHZ (\d+)% .* FPS ([0-9.]+)", camera)
assert rate and 85 <= int(rate[1]) <= 115 and float(rate[2]) > 0, "CAMERA pacing"
print(f"SDL CAMERA pacing: PASS ({rate[1]}% CPU speed, {rate[2]} FPS)")
sprite = log.split("SDL active sprite workload:", 1)[1].split("SDL sprite framebuffer agrees", 1)[0]
rate = re.search(r"SDL status: CPU 8MHZ (\d+)% .* FPS ([0-9.]+)", sprite)
assert rate and 85 <= int(rate[1]) <= 115 and float(rate[2]) > 0, "active sprite pacing"
print(f"SDL active sprite pacing: PASS ({rate[1]}% CPU speed, {rate[2]} FPS)")
dma = log.split("SDL active REU slideshow:", 1)[1].split("SDL REU slideshow framebuffer agrees", 1)[0]
rate = re.search(r"SDL status: CPU 8MHZ (\d+)% .* FPS ([0-9.]+)", dma)
assert rate and 85 <= int(rate[1]) <= 115 and float(rate[2]) > 0, "active DMA pacing"
print(f"SDL active REU slideshow pacing: PASS ({rate[1]}% CPU speed, {rate[2]} FPS)")
slow = log.split("SDL simulated present delay: 62 ms", 1)[1]
m = re.search(r"SDL status: CPU 8MHZ (\d+)% .* FPS ([0-9.]+)", slow)
skipped = re.search(r"SDL skipped guest frames: (\d+)", slow)
assert m and skipped, "slow-display timing diagnostics missing"
speed, fps, drops = int(m[1]), float(m[2]), int(skipped[1])
assert 85 <= speed <= 115 and 0 < fps <= 20 and drops > 0, (speed, fps, drops)
print(f"Slow SDL display pacing: PASS ({speed}% CPU speed, {fps} FPS, {drops} frame drops)")
PY_PACING
fi
