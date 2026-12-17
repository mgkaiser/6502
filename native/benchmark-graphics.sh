#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
root="$PWD"
out="$root/build/graphics-$(date +%Y%m%d-%H%M%S)"
dir="$out/model"
prof="$out/profiles"
mkdir -p "$prof"
exec > >(tee "$out/results.txt" "$root/build/results.txt") 2>&1
trap 'echo "Results: $root/build/results.txt; logs: $out"' EXIT
trap 'echo "Failed at line $LINENO; inspect $out"' ERR
cycles=${CYCLES:-65000000}
workload=${WORKLOAD:-native/graphics-workload.txt}
jobs=${JOBS:-$(nproc)}
git rev-parse HEAD
verilator --version
g++ --version
sha256sum "$workload"
for phase in release train pgo; do
  case "$phase" in
    release) flags="-O3 -DNDEBUG" ;;
    train) flags="-O3 -DNDEBUG -fprofile-generate=$prof -fprofile-update=atomic" ;;
    pgo) flags="-O3 -DNDEBUG -fprofile-use=$prof -fprofile-correction" ;;
  esac
  echo "=== graphics $phase ==="
  cmake -S native -B "$dir" -DCMAKE_BUILD_TYPE=Release -DCMAKE_CXX_COMPILER=g++ -DMGK1_THREADS=1 -DMGK1_DIAGNOSTICS=ON -DCMAKE_INTERPROCEDURAL_OPTIMIZATION=OFF -DCMAKE_CXX_FLAGS_RELEASE="$flags" > "$out/$phase-configure.log" 2>&1
  cmake --build "$dir" --target mgk1-sdl --clean-first -j "$jobs" > "$out/$phase-build.log" 2>&1
  if [[ "$phase" == pgo ]] && grep -Ei 'missing-profile|coverage-mismatch|profile count data file.*not found' "$out/$phase-build.log"; then exit 1; fi
  "$dir/mgk1-sdl" --script "$workload" --cycles "$cycles" 2> "$out/$phase-frames.log"
  if [[ "$phase" == train ]]; then
    if ! find "$prof" -name '*.gcda' -print -quit | grep -q .; then echo "Missing profile counters"; exit 1; fi
  fi
done
echo "Optimized interactive executable: $dir/mgk1-sdl"
