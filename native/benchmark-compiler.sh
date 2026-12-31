#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
cycles=${CYCLES:-10000000}
jobs=${JOBS:-$(nproc)}
run() {
  local name=$1; shift
  local dir="build/compiler-$name"
  mkdir -p "$dir"
  cmake -S native -B "$dir" -DCMAKE_BUILD_TYPE=Release -DMGK1_THREADS=1 -DMGK1_DIAGNOSTICS=ON "$@" > "$dir/configure.log" 2>&1
  cmake --build "$dir" --target mgk1 -j "$jobs" > "$dir/build.log" 2>&1
  echo "=== $name ==="
  "$dir/mgk1" --headless --benchmark --cycles "$cycles"
}
verilator --version
run baseline -DCMAKE_CXX_FLAGS_RELEASE="-O3 -DNDEBUG" -DCMAKE_INTERPROCEDURAL_OPTIMIZATION=OFF -DMGK1_VERILATOR_OPT=
run native -DCMAKE_CXX_FLAGS_RELEASE="-O3 -march=native -DNDEBUG"
run lto -DCMAKE_INTERPROCEDURAL_OPTIMIZATION=ON
run verilator-o3 -DMGK1_VERILATOR_OPT=-O3
# GCC PGO: train and rebuild in the same directory to preserve profile paths.
dir=build/compiler-pgo
prof="$(pwd)/$dir/profiles"
mkdir -p "$prof"
cmake -S native -B "$dir" -DCMAKE_BUILD_TYPE=Release -DMGK1_THREADS=1 -DMGK1_DIAGNOSTICS=ON -DCMAKE_CXX_FLAGS_RELEASE="-O3 -DNDEBUG -fprofile-generate=$prof" > "$dir/configure.log" 2>&1
cmake --build "$dir" --target mgk1 -j "$jobs" > "$dir/build.log" 2>&1
echo "=== PGO training (not comparable) ==="
"$dir/mgk1" --headless --cycles "$cycles"
cmake -S native -B "$dir" -DCMAKE_CXX_FLAGS_RELEASE="-O3 -DNDEBUG -fprofile-use=$prof -fprofile-correction" > "$dir/configure-use.log" 2>&1
cmake --build "$dir" --target mgk1 --clean-first -j "$jobs" > "$dir/build-use.log" 2>&1
echo "=== pgo ==="
"$dir/mgk1" --headless --benchmark --cycles "$cycles"
