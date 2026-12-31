#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
cycles="${CYCLES:-10000000}"
jobs="${JOBS:-$(nproc)}"
run() {
  local name="$1" geometry="$2" bulk="$3" polygon="$4" viewport="$5" object="$6"
  local dir="build/geometry-$name"
  mkdir -p "$dir"
  echo "=== $name: geometry=$geometry bulk=$bulk polygon=$polygon viewport=$viewport object=$object ==="
  cmake -S native -B "$dir" -DCMAKE_BUILD_TYPE=Release \
    -DMGK1_THREADS=1 -DMGK1_GEOMETRY="$geometry" \
    -DMGK1_GDC=ON -DMGK1_SPRITES=ON \
    -DMGK1_BULK="$bulk" -DMGK1_POLYGON="$polygon" \
    -DMGK1_VIEWPORT="$viewport" -DMGK1_OBJECT="$object" >"$dir/configure.log" 2>&1 || { tail -80 "$dir/configure.log"; return 1; }
  cmake --build "$dir" --target mgk1 -j "$jobs" >"$dir/build.log" 2>&1 || { tail -80 "$dir/build.log"; return 1; }
  "$dir/mgk1" --headless --benchmark --cycles "$cycles"
}
verilator --version
run baseline ON ON ON ON ON
run no-bulk ON OFF ON ON ON
run no-polygon ON ON OFF ON ON
run no-viewport ON ON ON OFF ON
run no-object ON ON ON ON OFF
run controller-only ON OFF OFF OFF OFF
run no-geometry OFF OFF OFF OFF OFF
