#!/usr/bin/env bash
# GCC profile-guided native build. Run from any directory.
set -euo pipefail
cd "$(dirname "$0")/.."
mode=${1:-headless}
case "$mode" in
  headless) target=mgk1 ;;
  sdl) target=mgk1-sdl ;;
  *) echo "Usage: $0 [headless|sdl]" >&2; exit 2 ;;
esac
threads=${THREADS:-1}
dir="build/pgo-$mode"
if [[ "$threads" != 1 ]]; then dir="$dir-t$threads"; fi
runner=()
if [[ -n "${CPUSET:-}" ]]; then runner=(taskset -c "$CPUSET"); fi
prof="$(pwd)/$dir/profiles"
jobs=${JOBS:-$(nproc)}
cycles=${CYCLES:-10000000}
mkdir -p "$dir"
# Remove stale counters before training a new model.
rm -rf "$prof"
mkdir -p "$prof"
cmake -S native -B "$dir" -DCMAKE_BUILD_TYPE=Release -DCMAKE_CXX_COMPILER=g++ -DMGK1_THREADS="$threads" -DMGK1_DIAGNOSTICS=ON -DCMAKE_INTERPROCEDURAL_OPTIMIZATION=OFF -DMGK1_VERILATOR_OPT= -DCMAKE_CXX_FLAGS_RELEASE="-O3 -DNDEBUG -fprofile-generate=$prof -fprofile-update=atomic"
cmake --build "$dir" --target "$target" -j "$jobs" > "$dir/train-build.log" 2>&1
if [[ "$mode" == sdl ]]; then
  echo "Train with BASIC and graphics demos; close the SDL window normally to save profiles."
  "${runner[@]}" "$dir/$target" --volatile-sd
else
  "${runner[@]}" "$dir/$target" --headless --cycles "$cycles"
fi
if ! find "$prof" -name '*.gcda' -print -quit | grep -q .; then
  echo "No GCC profile counters generated" >&2; exit 1
fi
cmake -S native -B "$dir" -DCMAKE_CXX_FLAGS_RELEASE="-O3 -DNDEBUG -fprofile-use=$prof -fprofile-correction"
cmake --build "$dir" --target "$target" --clean-first -j "$jobs" > "$dir/use-build.log" 2>&1
if grep -Ei 'missing-profile|coverage-mismatch|profile count data file.*not found' "$dir/use-build.log"; then
  echo "Profile warnings detected; inspect $dir/use-build.log before trusting results." >&2
  exit 1
fi
echo "Optimized executable: $dir/$target"
if [[ "$mode" == headless ]]; then
  "${runner[@]}" "$dir/$target" --headless --benchmark --cycles "$cycles"
fi

