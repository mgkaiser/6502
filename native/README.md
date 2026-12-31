# MGK-1 native runtime

Verilator compiles the MGK-1 RTL into a native headless simulator and SDL graphical runtime. 8-bit Studio is no longer a supported target on this branch. FPGA synthesis compatibility remains a design requirement.

## New machine setup (Ubuntu 24.04 / WSL2)

Install build dependencies:

```sh
sudo apt update
sudo apt install -y git build-essential cmake ninja-build libsdl2-dev pkg-config cc65 python3 autoconf flex bison help2man libfl-dev zlib1g-dev valgrind
mkdir -p ~/src
cd ~/src
git clone -b feature/native-emulator https://github.com/mgkaiser/6502.git
```

Build the benchmark reference version of Verilator (5.054-62-ge4c94116f):

```sh
cd ~/src
git clone https://github.com/verilator/verilator.git
cd verilator
git checkout e4c94116f
autoconf
./configure --prefix=/opt/verilator
make -j "$(nproc)"
sudo make install
```

Add these lines to ~/.bashrc (once), then open a new shell or source it:

```sh
export PATH=/opt/verilator/bin:$PATH
export VERILATOR_ROOT=/opt/verilator/share/verilator
```

```sh
source ~/.bashrc
verilator --version
cd ~/src/6502
cmake -S native -B build/native -DCMAKE_BUILD_TYPE=Release -DMGK1_THREADS=1
cmake --build build/native -j "$(nproc)"
ctest --test-dir build/native --output-on-failure
./build/native/mgk1 --headless --benchmark --cycles 10000000
./build/native/mgk1-sdl
```

Run executables from the repository root so relative ROM and SD preload paths resolve. SDL requires a graphical session (WSLg on WSL2). The smoke test checks bounded execution, not functional correctness. Interactive SDL runs on the emulator feature branch now share the persistent raw 4 MiB FAT16 image at `build/sdcard.img` with the companion emulator. Headless and bounded/scripted runs are volatile unless explicitly given an image. All diagnostic subsystem switches default to ON.

## Shared SD card (feature/native-emulator)

After rebuilding both runtimes from this branch, close one before starting
the other:

```sh
./build/emulator/mgk1-emu
./build/native/mgk1-sdl       # same build/sdcard.img
# Explicit path works in either executable (including headless):
./build/native/mgk1-sdl --sd-image /path/to/card.img
./build/native/mgk1-sdl --volatile-sd
```

The native host loads the card array after the RTL initial/reset cycles,
and saves changes periodically and on normal shutdown. The actual SPI
and FAT16 code is unchanged; the host only exposes the existing simulated
card backing array. Both runtimes share an exclusive lock, so a second
writer fails rather than corrupting the card. Keep the image outside
version control. The companion emulator and shared adapter pass their
tests; the actual native Verilator integration requires a fresh build
and cross-engine validation (Verilator unavailable on the executor).
Run `bash native/shared-sd-test.sh` after building the updated RTL target
to test a scratch card, with results in build/results.txt. No user card
is modified. If using separate checkouts, pass the same absolute path
to both. PGO training explicitly uses volatile media.

For subsystem benchmarks, run `bash native/benchmark-isolation.sh` or `bash native/benchmark-geometry.sh`. Record the Verilator version and machine alongside results.


## Profile-guided optimization (GCC)

```sh
bash native/build-pgo.sh headless
bash native/build-pgo.sh sdl
```

Headless training defaults to 10 million cycles (override CYCLES); JOBS controls compilation parallelism. SDL training is interactive: run BASIC, CAMERA.PRG and other graphics demos, then close the window normally. Each target is trained separately and rebuilt using its own profile counters. Executables are in build/pgo-headless/mgk1 and build/pgo-sdl/mgk1-sdl. Inspect use-build.log for profile warnings. The script discards old profile counters on each invocation. Retrain after RTL/compiler changes.

Measured idle throughput: 434635 to 912874 master cycles/s (2.10x). Active graphics performance is not yet validated. PGO is optional; normal Release builds are unchanged.


