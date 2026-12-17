#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
root="$PWD"
out="$root/build/thread-matrix-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$out"
exec > >(tee "$out/results.txt" "$root/build/results.txt") 2>&1
trap 'echo "Results: $root/build/results.txt; archive and logs: $out"' EXIT
trap 'echo "FAILED at line $LINENO; inspect $out"' ERR
cycles=${CYCLES:-10000000}
jobs=${JOBS:-$(nproc)}
cpus=${CPUSET:-0-15}
git rev-parse HEAD
git status --short
verilator --version
g++ --version
echo "CPU affinity: $cpus; cycles: $cycles"
for threads in ${THREAD_COUNTS:-1 2 4 8 16}; do
  dir="$out/t$threads"
  prof="$dir/profiles"
  mkdir -p "$prof"
  for phase in release train pgo; do
    case "$phase" in
      release) flags="-O3 -DNDEBUG" ;;
      train) flags="-O3 -DNDEBUG -fprofile-generate=$prof -fprofile-update=atomic" ;;
      pgo) flags="-O3 -DNDEBUG -fprofile-use=$prof -fprofile-correction" ;;
    esac
    echo "=== threads=$threads phase=$phase ==="
    cmake -S native -B "$dir" -DCMAKE_BUILD_TYPE=Release -DCMAKE_CXX_COMPILER=g++ -DMGK1_THREADS="$threads" -DMGK1_DIAGNOSTICS=ON -DCMAKE_INTERPROCEDURAL_OPTIMIZATION=OFF -DMGK1_VERILATOR_OPT=--stats -DCMAKE_CXX_FLAGS_RELEASE="$flags" > "$dir/$phase-configure.log" 2>&1
    cmake --build "$dir" --target mgk1 --clean-first -j "$jobs" > "$dir/$phase-build.log" 2>&1
    if [[ "$phase" == pgo ]] && grep -Ei 'missing-profile|coverage-mismatch|profile count data file.*not found' "$dir/$phase-build.log"; then exit 1; fi
    taskset -c "$cpus" "$dir/mgk1" --headless --benchmark --cycles "$cycles"
    if [[ "$phase" == train ]]; then
      if ! find "$prof" -name '*.gcda' -print -quit | grep -q .; then echo "Missing profile counters"; exit 1; fi
    fi
  done
  find "$dir" -type f \( -name '*mtask*' -o -name '*stats*' \) -print
done
