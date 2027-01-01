# MGK-1 native runtime

Verilator compiles the MGK-1 RTL into a native headless simulator and SDL graphical runtime. 8-bit Studio is no longer a supported target on this branch. FPGA synthesis compatibility remains a design requirement.

## macOS setup (Apple Silicon or Intel)

Install the native compiler tools if required (`xcode-select --install`),
then install dependencies with Homebrew:

```sh
brew install cmake ninja pkg-config sdl2 verilator icarus-verilog cc65
```

From the existing repository root on the same branch as the emulator:

```sh
git switch main
git pull --ff-only
export VERILATOR_ROOT="$(brew --prefix verilator)/share/verilator"
cmake -S native -B build/native -DCMAKE_BUILD_TYPE=Release -DMGK1_THREADS=1 \
  -DCMAKE_PREFIX_PATH="$(brew --prefix verilator);$(brew --prefix sdl2)"
cmake --build build/native -j"$(sysctl -n hw.ncpu)"
ctest --test-dir build/native --output-on-failure
./build/native/mgk1 --headless --benchmark --cycles 10000000
./build/native/mgk1-sdl
```

This graphical native runtime compiles `6502_simulator.v` (the shared RTL
reference), not the separate board-facing `top_fpga`. It does not require
FPGA toolchains or an X server on macOS. The Homebrew version need not
match the pinned Ubuntu benchmark version; record the version with
performance results.

### Shared RTL and board-facing FPGA tests

```sh
bash native/rtl-test.sh
```

The script runs the checked-in Icarus functional regressions, the clocked
FPGA-top CPU/MMIO/keyboard smoke, FPGA-video/REU/GDC integration test using actual
DMA and list handshakes, and FPGA-vs-native extended-video scanline and blitter test; it also compiles and Verilator-lints both tops.
It writes `build/results.txt` (same retrieval location, replaces the
previous test log) and uses no persistent SD media. The board-facing regressions passed in RTL CI on 57f3f13. The macOS CI job runs this same script with Homebrew Icarus and Verilator; a declaration-order portability fix addresses the reported Icarus 13.0 elaboration failure. They require an actual Icarus/Verilator installation.

For only the FPGA simulations:

```sh
mkdir -p build/rtl
iverilog -g2012 -I. -s fpga_top_tb -o build/rtl/fpga_top tests/fpga_top_tb.v
vvp build/rtl/fpga_top
iverilog -g2012 -I. -s fpga_gdc_tb -o build/rtl/fpga_gdc tests/fpga_gdc_tb.v
vvp build/rtl/fpga_gdc
iverilog -g2012 -I. -s fpga_video_tb -o build/rtl/fpga_video tests/fpga_video_tb.v
vvp build/rtl/fpga_video
```

The board-facing top implements the extended video contract and logical keyboard FIFO. FPGA testbench success is not proof of synthesis, timing closure, full BASIC boot or physical-board acceptance.
See the [programmer's reference](../docs/PROGRAMMERS_REFERENCE.md) for parity gaps.

## New machine setup (Ubuntu 24.04 / WSL2)

Install build dependencies:

```sh
sudo apt update
sudo apt install -y git build-essential cmake ninja-build libsdl2-dev pkg-config iverilog cc65 python3 autoconf flex bison help2man libfl-dev zlib1g-dev valgrind
mkdir -p ~/src
cd ~/src
git clone https://github.com/mgkaiser/6502.git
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

Run executables from the repository root so relative ROM and SD preload paths resolve. SDL requires a graphical session (WSLg on WSL2). The smoke test checks bounded execution, not functional correctness. Interactive SDL runs share the persistent raw 4 MiB FAT16 image at `build/sdcard.img` with the companion emulator. Headless and bounded/scripted runs are volatile unless explicitly given an image. All diagnostic subsystem switches default to ON.

## Shared SD card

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
version control. The companion emulator and actual Verilator reference passed cross-engine
SD image comparison and reload on the integration candidate ff5965f.
Run `bash native/shared-sd-test.sh` after building the updated RTL target
to test a scratch card, with results in build/results.txt. No user card
is modified. If using separate checkouts, pass the same absolute path
to both. PGO training explicitly uses volatile media.

## Cross-engine regression

From the repository root, run:

```sh
bash native/differential-test.sh
```

This builds a separate headless model and compares the independent emulator
with the native RTL. A second target runs **the very same guest workloads**
against the actual board-facing FPGA top:

```sh
# Short initial firmware/SPI/keyboard/disk gate:
bash native/fpga-test.sh --boot-only
# Full board-facing qualification, including graphics:
bash native/fpga-test.sh
```

Both scripts accept `JOBS=4` (or another appropriate build parallelism).
They require CMake, a C++17 compiler and Verilator; neither SDL nor a physical
FPGA is required. The board fixture holds reset while mounting the isolated
card, drives phase-related system and 4× renderer clocks at the production
`PIXEL_DIV=4` setting, and attaches the existing SDHC model to the actual
external SPI pins. Logical keyboard strokes use the real FIFO handshake.
The only host writes to guest-visible backing storage are initial card
mounts; there is no test ROM replacement or MMIO/VRAM injection.

The boot-only run checks the production BASIC prompt, typed arithmetic,
directory listing, mkdir/chdir/save/load/run, byte-identical 4 MiB card
images, opposite-engine reopen, delete/rmdir/catalog and final card equality.
The default board script runs the boot-only gate first, then the full run.
The full run additionally executes the five original BASIC suites, compares
GDCLIST indexed pixels, actual RGB raster and REU input, checks both paused
CAMERA pages/lists, verifies the SPACE sprite movement/animation endpoints
and rendered pixels, and compares all four DMASHOW REU pages and the
completed DMA playback; palette restoration and return to BASIC are checked.
Differences in host FPS, exact device-cycle timing and animation phases are
not failures unless they violate the tested guest behavior.

Each script replaces the familiar `build/results.txt`, so the same SCP
command continues to work. CI runs native and board pairwise comparisons as
separate jobs; both use the emulator as the common oracle and the same
committed ROM and SD preload. The board boot-only and full firmware gates passed on the user's native
macOS Verilator 5.054 at e954723; both pairwise
[Linux CI jobs](https://github.com/mgkaiser/6502/actions/runs/53171845690) passed. No synthesis,
physical SD/USB/HDMI or board timing claim is implied. The full dual-clock test can be substantially slower
than the native or emulator regression.

For subsystem benchmarks, run `bash native/benchmark-isolation.sh` or `bash native/benchmark-geometry.sh`. Record the Verilator version and machine alongside results.


## Profile-guided optimization (GCC)

```sh
bash native/build-pgo.sh headless
bash native/build-pgo.sh sdl
```

Headless training defaults to 10 million cycles (override CYCLES); JOBS controls compilation parallelism. SDL training is interactive: run BASIC, CAMERA.PRG and other graphics demos, then close the window normally. Each target is trained separately and rebuilt using its own profile counters. Executables are in build/pgo-headless/mgk1 and build/pgo-sdl/mgk1-sdl. Inspect use-build.log for profile warnings. The script discards old profile counters on each invocation. Retrain after RTL/compiler changes.

Measured idle throughput: 434635 to 912874 master cycles/s (2.10x). Active graphics performance is not yet validated. PGO is optional; normal Release builds are unchanged.


