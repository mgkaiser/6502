#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
root="$PWD"
cycles=${CYCLES:-10000000}
jobs=${JOBS:-$(nproc)}
# Detached worktrees preserve the current checkout and use identical historical RTL.
base=9db9c75817d06091043d44d8462e4737b56b37a9
gdc=496f54bcc0e5011c12469ee46be4d0dbab83ed7b
both=8eb37be57701ab88a1f2e7f780b7903e6a1b135f
for variant in baseline gdc viewport both; do
  work="$root/build/wide-matrix-$variant"
  if [[ -e "$work" ]]; then
    echo "Worktree already exists: $work; remove with git worktree remove --force before rerunning" >&2
    exit 1
  fi
  mkdir -p "$root/build"
  git worktree add --detach "$work" "$base"
  if [[ "$variant" == gdc || "$variant" == both ]]; then
    git -C "$work" restore --source="$gdc" -- gdc.v
  fi
  if [[ "$variant" == viewport || "$variant" == both ]]; then
    git -C "$work" restore --source="$both" -- viewport_clip.v
  fi
  # Use identical ROM/SD inputs from the running checkout, including locally generated firmware.
  for f in rom_init.vh rom_banks_init.vh sd_tests_init.vh; do
    if [[ -f "$root/$f" ]]; then cp "$root/$f" "$work/$f"; fi
  done
  (
    cd "$work"
    dir="$work/build/bench"
    prof="$work/build/profiles"
    mkdir -p "$dir" "$prof"
    configure() {
      cmake -S native -B "$dir" -DCMAKE_BUILD_TYPE=Release -DCMAKE_CXX_COMPILER=g++ -DMGK1_THREADS=1 -DMGK1_DIAGNOSTICS=ON -DCMAKE_INTERPROCEDURAL_OPTIMIZATION=OFF -DMGK1_VERILATOR_OPT= -DCMAKE_CXX_FLAGS_RELEASE="$1" > "$dir/configure.log" 2>&1
    }
    build() {
      cmake --build "$dir" --target mgk1 -j "$jobs" "$@" > "$dir/build.log" 2>&1
    }
    configure "-O3 -DNDEBUG"
    build
    echo "=== $variant Release ==="
    "$dir/mgk1" --headless --benchmark --cycles "$cycles"
    configure "-O3 -DNDEBUG -fprofile-generate=$prof"
    build --clean-first
    "$dir/mgk1" --headless --cycles "$cycles" > "$dir/training.log"
    find "$prof" -name '*.gcda' -print -quit | grep -q .
    configure "-O3 -DNDEBUG -fprofile-use=$prof -fprofile-correction"
    build --clean-first
    if grep -Ei 'missing-profile|coverage-mismatch|profile count data file.*not found' "$dir/build.log"; then
      echo "Profile warnings: $variant" >&2; exit 1
    fi
    echo "=== $variant PGO ==="
    "$dir/mgk1" --headless --benchmark --cycles "$cycles"
  )
done
