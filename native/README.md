# MGK-1 native runtime

Verilator compiles the MGK-1 RTL into a native headless simulator and SDL graphical runtime. 8-bit Studio is no longer a supported target on this branch. FPGA synthesis compatibility remains a design requirement.

## New machine setup (Ubuntu 24.04 / WSL2)

Install build dependencies:

```sh
sudo apt update
sudo apt install -y git build-essential cmake ninja-build libsdl2-dev pkg-config cc65 python3 autoconf flex bison help2man libfl-dev zlib1g-dev valgrind
mkdir -p ~/src
cd ~/src
git clone -b feature/native-verilator-current https://github.com/mgkaiser/6502.git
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

Run executables from the repository root so relative ROM and SD preload paths resolve. SDL requires a graphical session (WSLg on WSL2). The smoke test checks bounded execution, not functional correctness. The SD image remains volatile; persistence is planned. All diagnostic subsystem switches default to ON.

For subsystem benchmarks, run `bash native/benchmark-isolation.sh` or `bash native/benchmark-geometry.sh`. Record the Verilator version and machine alongside results.


## Profile-guided optimization (GCC)

```sh
bash native/build-pgo.sh headless
bash native/build-pgo.sh sdl
```

Headless training defaults to 10 million cycles (override CYCLES); JOBS controls compilation parallelism. SDL training is interactive: run BASIC, CAMERA.PRG and other graphics demos, then close the window normally. Each target is trained separately and rebuilt using its own profile counters. Executables are in build/pgo-headless/mgk1 and build/pgo-sdl/mgk1-sdl. Inspect use-build.log for profile warnings. The script discards old profile counters on each invocation. Retrain after RTL/compiler changes.

Measured idle throughput: 434635 to 912874 master cycles/s (2.10x). Active graphics performance is not yet validated. PGO is optional; normal Release builds are unchanged.

