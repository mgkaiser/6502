# MGK-1 native functional emulator — first milestone

A separate C++17 implementation of the guest-visible MGK-1 machine. No
Verilator dependency, no changes to the RTL or firmware. The development
baseline is feature/native-verilator-current at 094ca9a. Run from the
repository root with the exact same generated ROM initialization files as
the RTL simulator (rom_init.vh and rom_banks_init.vh).

## Build and run

On Ubuntu: sudo apt install build-essential pkg-config libsdl2-dev
(SDL2 is only needed for the interactive target).

```sh
make -C emulator -j4
./build/emulator/mgk1-emu --cycles 8000000 --type 'PRINT 2+2'
bash emulator/test.sh
```

The test script writes **build/results.txt**, retaining the previous SCP
path, and a rendered final frame at build/emulator/screen.ppm. The default
scripted key delay is now 10,000 **virtual master cycles** (1.25 ms at 8 MHz),
with FIFO backpressure. Override with --key-delay N; --type-at N controls
when typing starts (default 1,000,000 cycles). Use --trace for instruction
boundary state; trace logging is deliberately not part of performance runs.
Headless execution stops at the first whole-instruction boundary at or
after the requested budget. It does not render every frame.

### Interactive SDL

```sh
make -C emulator sdl
./build/emulator/mgk1-emu-sdl
# Optional: run as fast as the host can render/execute
./build/emulator/mgk1-emu-sdl --uncapped
# If X11 forwarding is in use and SDL chooses another backend:
SDL_VIDEODRIVER=x11 ./build/emulator/mgk1-emu-sdl
```

Normal SDL mode limits virtual master time to 8 MHz; --uncapped removes
that throttle. Keyboard mapping matches the existing native harness;
Ctrl+backslash triggers RESTORE. The existing X11 forwarding/session
requirements still apply. SDL2 development headers were unavailable in the
initial validation environment, so the SDL target is source-only until
built and exercised on the user's host.

## Implemented and tested

- Instruction-level CMOS 6502 core, including decimal arithmetic, CMOS
  addressing, interrupts and the documented common opcodes. Rockwell bit
  instructions, WAI/STP and reserved NOP handling are included but not
  qualified against the MGK RTL. A full independent opcode suite and
  differential tests are still required. The current RTL disables its
  corrected BCD flag option, so differences must be investigated rather
  than blindly forcing architectural agreement.
- Unbanked RAM, fifteen selectable ROM banks, fixed ROM, I/O decode and
  invalid bank behavior. Existing sparse Verilog ROM initialization
  assignments are parsed; unassigned bytes use the RTL's EA fill.
- VRAM pointer read/write/advance/wrap, palette, tile and bitmap background
  rendering, scrolling, split modes, page flip registers, frame snapshots,
  keyboard FIFO/RESTORE, IRQ controller, timers, CPU speed control and
  benchmark counter. Coverage varies; synthetic tests are smoke tests.
- Virtual raster: 309 master clocks per line, 262 lines per frame, 240
  visible lines, matching the current native RTL clock/raster settings.
  This implies ~98.8 virtual frames/sec at the current 8 MHz reference;
  it is not a claim about the eventual physical 60 Hz FPGA output.
- Verified actual published firmware 1.261216203137 boot, 47103 bytes free,
  PRINT 2+2 = 4, and FOR I=1 TO 3:PRINT I:NEXT. Synthetic tests cover
  representative CPU, memory map, pointer, IRQ/timer, keyboard and rendering.
  A 65M-master-cycle idle/typing smoke run completed in about 0.30s on the
  development executor. This is intentionally not the CAMERA.PRG workload
  and cannot be compared directly with the full-RTL graphics benchmark.

## Known gaps and next priorities

This is **not yet a fully compatible emulator**. No SD SPI/FAT16, REU,
VRAM DMA, GDC, blitter, sprites/collision, or math/geometry accelerators
are implemented yet. Unimplemented/reserved MMIO accesses are counted
in headless output; collision/blitter behavior is explicitly stubbed.
Do not run graphics/storage regression suites and interpret failures as
firmware bugs. First add storage (byte-level SPI SDHC, existing preload,
persistent image), then complete graphics and accelerators. Always issue
CHDIR "GRAPHICS" before running a graphics demo from the SD image.

Devices are advanced by instruction time, not by toggling RTL clocks.
CPU accesses execute in program order, but dummy bus cycles, precise
intra-instruction timing and simultaneous event/ACK arbitration are not
modeled. Rendering currently samples VRAM at presentation time, not
on each scanline, so changes during a visible frame are not reproduced
exactly. Interrupts and device deadlines are approximated at instruction
boundaries. All of these are tracked parity work, not reasons to modify
the reference hardware.

Retain the Verilator target for cycle/reference validation and FPGA
bring-up. More Verilator performance optimization is backlog.
Physical FPGA synthesis/timing closure remains unverified.
