#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
root="$PWD"
out="$root/build/profile-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$out"
exec > >(tee "$out/results.txt" "$root/build/results.txt") 2>&1
trap 'echo "Report: $root/build/results.txt; archived report and logs: $out"' EXIT
trap 'echo "Failed at line $LINENO; inspect logs in $out" >&2' ERR
cycles=${CYCLES:-100000}
train=${TRAIN_CYCLES:-10000000}
jobs=${JOBS:-$(nproc)}
git rev-parse HEAD
git status --short
verilator --version
g++ --version | head -1
valgrind --version
echo "Profile cycles: $cycles; training cycles: $train"
dir="$out/model"
prof="$out/gcc-profile"
mkdir -p "$prof"
configure() {
 cmake -S native -B "$dir" -DCMAKE_BUILD_TYPE=Release -DCMAKE_CXX_COMPILER=g++ -DMGK1_THREADS=1 -DMGK1_DIAGNOSTICS=ON -DCMAKE_INTERPROCEDURAL_OPTIMIZATION=OFF -DMGK1_VERILATOR_OPT= -DCMAKE_CXX_FLAGS_RELEASE="$1" > "$out/configure-$2.log" 2>&1
}
build() {
 cmake --build "$dir" --target mgk1 --clean-first -j "$jobs" > "$out/build-$1.log" 2>&1
}
profile() {
 local mode=$1
 echo "=== $mode ==="
 "$dir/mgk1" --headless --benchmark --cycles "$train"
 valgrind --tool=callgrind --callgrind-out-file="$out/callgrind-$mode.out" --log-file="$out/valgrind-$mode.log" "$dir/mgk1" --headless --cycles "$cycles" > "$out/run-$mode.log" 2>&1
 callgrind_annotate --inclusive=no --threshold=95 "$out/callgrind-$mode.out" > "$out/annotate-$mode.txt"
 cat "$out/annotate-$mode.txt"
}
configure "-O3 -g -DNDEBUG" release
build release
profile release
configure "-O3 -g -DNDEBUG -fprofile-generate=$prof" train
build train
"$dir/mgk1" --headless --cycles "$train" > "$out/training.log" 2>&1
find "$prof" -name '*.gcda' -print -quit | grep -q .
configure "-O3 -g -DNDEBUG -fprofile-use=$prof -fprofile-correction" pgo
build pgo
if grep -Ei 'missing-profile|coverage-mismatch|profile count data file.*not found' "$out/build-pgo.log"; then exit 1; fi
profile pgo
