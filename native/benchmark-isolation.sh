#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
cycles="${CYCLES:-10000000}"
jobs="${JOBS:-$(nproc)}"
run() {
  local name="$1" geometry="$2" gdc="$3" sprites="$4"
  local dir="build/isolation-$name"
  mkdir -p "$dir"
  echo "=== $name: geometry=$geometry gdc=$gdc sprites=$sprites ==="
  cmake -S native -B "$dir" -DCMAKE_BUILD_TYPE=Release \
    -DMGK1_THREADS=1 -DMGK1_GEOMETRY="$geometry" \
    -DMGK1_GDC="$gdc" -DMGK1_SPRITES="$sprites" >"$dir/configure.log" 2>&1 || { tail -80 "$dir/configure.log"; return 1; }
  cmake --build "$dir" --target mgk1 -j "$jobs" >"$dir/build.log" 2>&1 || { tail -80 "$dir/build.log"; return 1; }
  "$dir/mgk1" --headless --benchmark --cycles "$cycles"
}
verilator --version
run baseline ON ON ON
run no-geometry OFF ON ON
run no-gdc ON OFF ON
run no-sprites ON ON OFF
run minimal OFF OFF OFF
