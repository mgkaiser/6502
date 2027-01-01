# MGK-1 native functional emulator

A separate C++17 implementation of the guest-visible MGK-1 machine. No
Verilator dependency, no changes to the RTL or firmware. The development
baseline is feature/native-verilator-current at 094ca9a. The emulator
uses the same generated ROM initialization and SD preload files as the
RTL simulator (rom_init.vh, rom_banks_init.vh, sd_tests_init.vh).

The [MGK-1 Programmer's Reference](../docs/PROGRAMMERS_REFERENCE.md) is the
canonical guest memory/I/O map and KERNAL ABI. The test script checks it
for drift before running functional tests.

## Build and play

On Ubuntu: `sudo apt install build-essential pkg-config libsdl2-dev python3`.

From the repository root:

```sh
make -C emulator -j4
./build/emulator/mgk1-emu
```

**The default executable is now windowed.** It opens a 768×756 resizable
SDL2 window with a software renderer (no OpenGL/EGL requirement), and
runs until you close it. Normal mode paces the virtual master clock
at 8 MHz; `--uncapped` removes the throttle. The old
`mgk1-emu-sdl` name remains an alias for the same executable.

The bottom status bar stays outside the 256×240 guest framebuffer.
For example, `CPU 8MHZ 100% (8.00MHZ) | FPS 98.8` shows the selected
guest clock ($BFED), achieved real-time speed as a percentage, effective
MHz estimate and actual new guest frames presented to SDL per second.
Values refresh every half-second. 100% is real-time speed, even when the
guest selects 1, 2 or 4 MHz; above 100% is possible with `--uncapped`.
Effective MHz is selected MHz times master-clock pacing, not an
instruction-throughput or DMA-stall measurement. FPS counts distinct guest
frames presented, not simulated VBLANK events or host-only redraws.
With SSH/XQuartz, a slow SDL presentation may lower FPS. CPU pacing
is independent of presentation: after a blocked draw the emulator advances
toward its wall-clock deadline and displays the newest guest frame, skipping
older visual frames. A 62 ms dummy-driver presentation delay is tested in
the regression (about 15 FPS while maintaining 8 MHz pacing). SDL exit
diagnostics include skipped guest frames. Guest time never jumps to reduce
backlog; after a suspension or more than one second of wall-clock debt,
the pacing epoch is rebased. Uncapped mode also skips frames to avoid
frontend presentation throttling. This does not guarantee full speed if
the actual host cannot emulate the required cycles.
The bar is host-only; guest VRAM, screenshots and headless rendering
remain unchanged. No font or extra SDL dependency is required.

When using XQuartz, reconnect with SSH X11 forwarding (e.g. `ssh -Y`)
if the forwarded display becomes stale. On Linux, with DISPLAY set
and no WAYLAND_DISPLAY, the emulator selects SDL's X11 driver unless
the user explicitly selects another one. To force X11:

```sh
echo "$DISPLAY"
SDL_VIDEODRIVER=x11 ./build/emulator/mgk1-emu
```

A successful GUI launch reports its SDL driver and software renderer;
a missing/failed display reports a readable error with environment
details rather than silently falling back to headless execution.
The interactive target was compiled against SDL2 and verified with
the explicitly selected dummy video backend, including frame
presentation and typed BASIC input; user confirmed real XQuartz text/tile output. Direct GDC bitmap output
is headless-tested; the user's interactive bitmap confirmation is pending.

Ctrl+backslash triggers RESTORE. Ctrl+C in the window is passed to BASIC;
Ctrl+C in the terminal requests a clean simulator exit.

## SD card

The default interactive image is `build/sdcard.img`, **shared with the native Verilator simulator** (`build/native/mgk1-sdl`) on this branch.
On first launch it is seeded from the exact RTL FAT16 preload
(TESTS and GRAPHICS, including CAMERA.PRG). Subsequent launches open
the existing image and preserve changes. Alternate cards can be
selected with `--sd-image /path/to/card.img`. Use `--volatile-sd`
for a fresh, in-memory copy that never changes a persistent card.

The byte-level SPI HC model handles firmware's actual sector access,
not a mapping from BASIC filenames to host files. Existing images
must be exactly 4 MiB; incorrectly sized images are rejected without
overwrite. A complete block write is committed after its CRC bytes
(the RTL writes bytes as they arrive). The host backing file is
atomically replaced on clean exit and after a half-second of quiet
interactive writes. The Verilator harness checkpoints periodically and on
normal exit. Both hold an exclusive advisory lock on the image; close
one before opening the other. Abrupt termination may lose recent writes;
keep backups of important programs.
A persistent card preserves files rather than automatically being
reseeded when the repository's preload changes. Select a new image
filename or use --volatile-sd if you want the latest preload.

To add the corrected affine demo to your **existing** persistent card,
close both engines and run from the repository root:

```sh
make -C emulator headless
python3 scripts/install_affine_demo.py
./build/emulator/mgk1-emu
```

Then `CHDIR "GRAPHICS"`, `LOAD "AFFINE.BAS"`, `RUN` in BASIC.
The installer uses the card's exclusive lock, a staged guest SAVE and
independent LOAD/RUN framebuffer verification; an existing changed card
gets a uniquely named backup. It never overwrites a conflicting file.
Use `--sd-image /path/to/card.img` for another image.

For the scanline road and textured convex quad demos:

```sh
python3 scripts/install_affine_demo.py --demo road
python3 scripts/install_affine_demo.py --demo quad
./build/emulator/mgk1-emu
```

In BASIC, `CHDIR "GRAPHICS"`, then `LOAD "ROAD.BAS"` or
`LOAD "QUAD.BAS"` and `RUN`. Road table construction takes longer
than the quad; wait for the complete road before pressing a key.
Try without modifying the persistent SD card using
`--volatile-sd --script emulator/road-workload.txt` or
`--volatile-sd --script emulator/quad-workload.txt`.



## Tests and benchmarks

```sh
bash emulator/test.sh
# Headless-only variant (no SDL2 dev dependency):
HEADLESS_ONLY=1 bash emulator/test.sh
# Or invoke headless directly:
./build/emulator/mgk1-emu --headless --cycles 8000000 --type 'PRINT 2+2'
./build/emulator/mgk1-emu-headless --cycles 65000000 --script emulator/disk-workload.txt
```

The test script writes **build/results.txt**, retaining the previous SCP
path and rendered frames at build/emulator/screen.ppm (text),
build/emulator/bitmap.ppm (bitmap), build/emulator/sprites.ppm (sprites),
build/emulator/dma.ppm (REU slideshow), build/emulator/list.ppm
(command-list demo), build/emulator/cube.ppm (CPU-side math cube) and
build/emulator/camera.ppm (autonomous scene).
Tests always use volatile or temporary isolated media, never the user's
interactive card. Headless mode defaults to volatile SD media and an
8M-cycle budget. The separate `make -C emulator headless` target
requires only C++17 and make (no SDL dependency).
Bounded or scripted GUI runs also default to volatile media; pass
--sd-image explicitly to use the shared card in a scripted run.
The GUI also accepts --headless/--benchmark to select uncapped headless
execution. --benchmark implies --headless.

Both launch modes accept scripts in the same virtual-cycle/command
format as native/graphics-workload.txt, including @ESC. The default
key delay is 10,000 virtual master cycles (1.25 ms at 8 MHz), with
FIFO backpressure. --key-delay N and --type-at N override the typing
schedule. --trace logs CPU boundary state; do not use for benchmarking.
Headless execution stops on the first instruction or bounded RAM-DMA
stall-chunk boundary at or after the requested budget and does not render every frame.

## Implemented and tested

- Existing firmware boots to BASIC, reports 47103 bytes free, and
  executes arithmetic and FOR/NEXT.
- Unmodified TESTS/ALL.BAS loaded through SPI/FAT16 and reports
  **PASS 17 / FAIL 0**. BASIC MKDIR, CHDIR, CATALOG, SAVE, LOAD, RUN,
  DELETE and RMDIR tested, including saved-program persistence after
  opening a separate machine against the same image.
- Bitmap MODE 0, PLOT and LINE now work through the published BASIC firmware.
  The original disk-loaded GRAPHICS/GDC.BAS renders 20,650 nonblack pixels
  and returns to text on a keypress. Direct GDC line, rectangle, fill and clear
  commands are implemented with status, clipping and completion IRQ.
  `MODE 0` by itself selects the (initially black) bitmap at $10000.
  To play the radial demo in the window automatically:
  ```sh
  ./build/emulator/mgk1-emu --volatile-sd --script emulator/bitmap-workload.txt
  ```
- REU-backed GDC command lists implement all existing record types,
  including outline and filled polygons (3–16 vertices), half-open
  even-odd scan conversion, clipping and two-clock REU fetch handshake.
  The list byte budget includes its FF terminator. Unit tests mirror
  the RTL's shared-edge and concave cases and exercise malformed lists,
  bounds, IRQ, contention and independent rational polygon coverage.
  Original TESTS/LIST.BAS passes 5/5 and the published KERNAL GDC
  SUBMIT/WAIT/STATUS calls work. The original GRAPHICS/GDCLIST.BAS
  renders its rectangle and triangle and returns to text on a key. SDL
  dummy matches the headless framebuffer byte-for-byte (43,200 nonblack
  pixels) at 100% 8 MHz pacing and 99.8 FPS on the test host.
  To run it:
  ```sh
  ./build/emulator/mgk1-emu --volatile-sd --script emulator/list-workload.txt
  ```
- All 64 hardware sprites are implemented: 1bpp/2bpp, independent
  expansion and flips, palette colors, transparency, clipping, sprite
  priority and behind-foreground behavior in all three background modes.
  Sticky collision registers $BF1D–$BF25 and level PIC source 7 work even
  headless. Tests include all 64 collision bits, clear/ack ordering and
  descriptor updates by the blitter. The original GRAPHICS/SPACE.BAS
  moves and animates four sprites, reaches x=240 and exits on a key.
  SDL dummy test presents the same final framebuffer byte-for-byte as
  headless and retains 100% selected 8 MHz pacing on the test host.
  Run it interactively:
  ```sh
  ./build/emulator/mgk1-emu --volatile-sd --script emulator/sprite-workload.txt
  ```
- 256 KiB REU: all five DMA commands (RAM↔REU, fill, VRAM↔REU), 64 KiB
  length-zero semantics, preflight range checks, busy/W1C and completion
  IRQ, CPU suspension for main-RAM DMA, and asynchronous fill/video DMA.
  Tests exercise boundary crossings, CPU-port/blitter/GDC priority and
  REU reset retention. Original TESTS/REU.BAS passes 10/10; KERNAL DMA
  START/WAIT/STATUS/SIZE and VRAM round trip pass. The original
  GRAPHICS/DMASHOW.BAS constructs four 60 KiB images, saves and restores
  every byte of each image, and restores text mode and palette on key exit.
  SDL dummy test matches the headless framebuffer byte-for-byte and
  reports 100% 8 MHz pacing at 97.8 FPS on the test host.
  Run it interactively (allow roughly eight virtual seconds for setup):
  ```sh
  ./build/emulator/mgk1-emu --volatile-sd --script emulator/dma-workload.txt
  ```
- Math accelerator at $BFB0–$BFBF: unsigned/signed multiply,
  256-phase Q8.8 trig, fixed-point divide/reciprocal and wide signed/
  unsigned divide with remainder. Exact RTL trig table, 32-master-clock
  division, ignored busy writes and atomic completion. Original
  GRAPHICS/MATHHW.BAS (6/6), DIVHW.BAS (5/5), and published ROM
  math entry points pass. These can be run from GRAPHICS using LOAD/RUN.
  Existing GEOTEST.PRG passes all eight CPU-side geometry stages and
  MATHBEN.PRG reports all three benchmark stages. CUBELIVE.PRG animates
  a math-driven native 3D cube; Escape restores BASIC. The regression
  checked 2,401 nonblack pixels, byte-identical headless/SDL frames,
  and 100% CPU pacing at 87.8 host FPS (SDL dummy backend).
  Run it interactively (uses the unmodified disk workload):
  ```sh
  ./build/emulator/mgk1-emu --volatile-sd --script emulator/cube-workload.txt
  ```
- Autonomous REU geometry: all existing transform/projection/polygon,
  sorted and unsorted scene, object transform, lighting, generated GDC
  list and auto-render/present modes. Shared RTL fixtures, arithmetic and
  allocation boundaries, clipping and split, sort and shading, DMA/GDC
  ownership and scheduled presentation are tested. The original
  GRAPHICS/CAMERA.PRG now runs, with pause/zoom/reset/Escape tested;
  99 page flips over two virtual seconds (49.5 scene FPS), distinct from
  host presentation FPS. The SDL dummy regression delivered 100% CPU
  pacing at 97.8–99.9 host FPS and matched the 2,637-pixel, three-visible-color
  headless snapshot byte for byte. The stock demo uses palette index 160 (black)
  on one face, so the regression checks nonzero indexed drawing pixels
  as well as visible RGB. Always CHDIR "GRAPHICS" before graphics demos.
  ```sh
  ./build/emulator/mgk1-emu --volatile-sd --script emulator/camera-workload.txt
  ```
  Controls: +/- speed, 0 pause, W/S elevation, Z/X zoom, R reset,
  Q/Escape exit.
- Blitter now supports asynchronous forward copy/fill, 18-bit wrap,
  row strides, busy state and instruction-boundary CPU-port arbitration.
  The real firmware's console scrolling now works, including long
  BASIC regression output and disk catalogs.
- SPI controller implements busy, select, clock-speed and data registers;
  SDHC init, single-block read/write, bounds and persistent backing.
- Instruction-level CMOS 6502, RAM/ROM banks, established MMIO, VRAM
  pointer, palette, tile/bitmap backgrounds, scrolling, split modes,
  page flips, keyboard/RESTORE, IRQ, timers, CPU speed and benchmark
  counter. Full independent opcode/differential qualification still
  pending. Rockwell, WAI/STP and reserved NOP behavior are not qualified
  against the RTL; its corrected BCD flag option is currently disabled.
- Virtual raster: 309 cycles/line, 262 lines/frame, 240 visible lines.
  This implies ~98.8 frames/sec at the current native 8 MHz reference;
  it is not a claim about eventual 60 Hz FPGA output.
- The common backing-image layer and the native simulator adapter were
  tested against an emulated RTL byte array including contention between
  the two writers. The real Verilator build/runtime handoff remains to be
  qualified on a machine with Verilator installed. Run
  `bash native/shared-sd-test.sh` after rebuilding it.

## Known gaps and next priorities

This is **not yet a cycle-exact or fully qualified emulator**. The current
published functional device set, including autonomous geometry, is
implemented. Unimplemented/reserved MMIO accesses are counted in output.
The headless disk/BASIC throughput is not directly comparable with the
full Verilator CAMERA.PRG benchmark.

Next: cross-engine differential regression with the same firmware/SD,
then integrate the emulator and RTL/FPGA work into main. FPGA-specific
feature closure, synthesis and board qualification remain separate.

Devices advance by instruction time rather than toggling RTL clocks.
CPU bus accesses are ordered but dummy cycles, exact intra-instruction
timing and simultaneous arbitration are not represented. SPI deadlines
use 16 or 256 master cycles per byte; card responses follow the RTL
command subset (no CRC validation or physical SD signal modeling).
Blitter advances one byte per available master cycle, subtracting
CPU VRAM accesses at instruction boundaries. REU DMA models two
master-clock phases per byte; the relevant VRAM phase takes priority
over blitter/GDC and yields to the CPU. Direct GDC progresses per
master-clock candidate pixel while yielding visible writes to the
higher-priority port owners; exact arbitration still requires RTL
comparison. Geometry calculates with host integer arithmetic and
publishes output in vertex/face/record chunks using RTL-derived
master-clock latency estimates; exact intermediate bytes on reset and
simultaneous ownership timing may differ. RAM DMA advances the peripherals without executing CPU
instructions, in bounded chunks of at most 256 master clocks. Rendering samples VRAM
at presentation time, not per scanline. Sprite collisions advance with
the next-line raster schedule, grouped into four-clock sprite slots;
mid-group edits and exact simultaneous VRAM accesses remain approximate.
These are tracked parity work,
not reasons to modify the reference hardware.

Retain Verilator for reference validation and FPGA bring-up. Use
`bash native/rtl-test.sh` for separate shared RTL and FPGA-specific
regressions; see the programmer reference for FPGA compatibility gaps. Further
Verilator performance optimization is backlog; physical FPGA
synthesis and timing closure remain unverified.
