# MGK-1 native runtime (experimental)

First milestone: compile the existing browser RTL with Verilator and execute a bounded headless simulation. No RTL fork, SDL dependency or firmware change.

From repository root on WSL2/Linux:
```sh
cmake -S native -B build/native -DCMAKE_BUILD_TYPE=Release
cmake --build build/native -j "$(nproc)"
./build/native/mgk1 --headless --benchmark --cycles 10000000
ctest --test-dir build/native --output-on-failure
```

Run from repository root so relative firmware paths resolve. Requires Verilator with CMake integration, CMake and a C++ compiler. The smoke test checks bounded execution only, not BASIC boot or functional correctness. Reported cycles are top-level clock cycles, not CPU instructions or necessarily CPU cycles. Sync edges are diagnostic counts, not validated video frames. No SDL display, keyboard input or persistent SD integration yet.

Status: source candidate, compilation and runtime validation pending. Next: resolve lint/build errors without breaking 8-bit Studio; verify firmware boot; implement SDL capture and keyboard handshake; run existing regression suite; benchmark GDC.
