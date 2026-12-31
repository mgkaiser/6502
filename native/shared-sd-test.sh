#!/usr/bin/env bash
# Cross-engine round trip against a scratch card; never opens build/sdcard.img.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
{
    echo "MGK-1 cross-emulator/Verilator SD persistence test"
    git rev-parse HEAD 2>/dev/null || true
    make -C emulator headless
    rtl="${RTL_SDL:-build/native/mgk1-sdl}"
    if [[ ! -x "$rtl" ]]; then
        echo "Build the updated Verilator SDL target first: cmake -S native -B build/native -DCMAKE_BUILD_TYPE=Release && cmake --build build/native -j"
        exit 1
    fi
    cat > "$tmp/write.txt" <<'SCRIPT'
1000000 MKDIR "SHARED"
4000000 CHDIR "SHARED"
7000000 10 PRINT "SHARED CARD OK"
10000000 SAVE "E2V.BAS"
SCRIPT
    cat > "$tmp/rtl.txt" <<'SCRIPT'
4000000 CHDIR "SHARED"
12000000 LOAD "E2V.BAS"
30000000 SAVE "V2E.BAS"
SCRIPT
    cat > "$tmp/read.txt" <<'SCRIPT'
1000000 CHDIR "SHARED"
4000000 LOAD "V2E.BAS"
7000000 RUN
SCRIPT
    emu=build/emulator/mgk1-emu-headless
    "$emu" --cycles 18000000 --sd-image "$tmp/card.img" --script "$tmp/write.txt"
    SDL_VIDEODRIVER=dummy "$rtl" --sd-image "$tmp/card.img" --cycles 65000000 \
        --script "$tmp/rtl.txt" --key-delay 10000 --allow-text
    "$emu" --cycles 15000000 --sd-image "$tmp/card.img" --script "$tmp/read.txt" | tee "$tmp/read.log"
    grep -qx 'SHARED CARD OK' "$tmp/read.log"
    echo "Actual emulator -> Verilator -> emulator saved BASIC round trip: PASS"
} 2>&1 | tee build/results.txt
