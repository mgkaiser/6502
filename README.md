# MGK-1 Personal Computer

The MGK-1 is a custom 65C02 computer in Verilog, with banked firmware, independent 256 KiB video memory, tile and bitmap graphics, sprites, Microsoft-derived BASIC, FAT16 storage and a KERNAL interface. Verilator is the supported simulator target on this development branch; 8-bit Studio compatibility has been retired. The FPGA backend remains experimental, not a finished physical computer.

## Documentation

### Start here
- [Current project state](docs/PROJECT_STATE.md) — concise handoff, tested baseline, active directions, commands and open gaps.
- [Programmer's reference](docs/PROGRAMMERS_REFERENCE.md) — CPU, memory, zero page, I/O, VRAM, KERNAL ABI and compatibility.
- [BASIC language and extension reference](docs/BASIC.md) — complete syntax, MGK extensions, examples, token ABI and maintenance gate.
- [Native emulator](emulator/README.md) — install, build, test and run.
- [Native Verilator / FPGA simulation](native/README.md) — RTL reference setup, testing and benchmarks.
- [Regression procedure](tests/REGRESSION.md) — functional and parity validation.

### System specifications
- [KERNAL API](firmware/KERNAL.md) — firmware calls and calling conventions.
- [Interrupt controller](firmware/INTERRUPTS.md) — IRQs, timers and RESTORE.
- [REU / DMA](firmware/REU.md) — expansion memory and DMA interface.
- [Geometry API](GRAPHICS/geometry_api.md) — hardware geometry and rendering commands.
- [World and physics design](firmware/WORLD_PHYSICS.md) — proposed camera, collision and physics architecture.
- [ROM allocation](docs/ROM_MAP.md) — generated firmware bank allocation.

### Roadmap and design proposals
- [Development roadmap](docs/ROADMAP.md) — project priorities, progress and history.
- [Deferred community preview checklist](docs/RELEASE_PREVIEW.md) — future release gates; not the current milestone.
- [MGK# language](docs/MGKSHARP.md) — proposed programming language and compiler.
- [Floating-point coprocessor](docs/COPROCESSOR.md) — proposed hardware math and instruction interface.
- [Affine engine](docs/AFFINE.md) — implemented V1 affine blitter and staged scanout/textured quad design.
- [BASIC hardware coverage plan](docs/BASIC_EXTENSIONS_PLAN.md) — first-class BASIC access to all implemented hardware.

### Physical hardware (design stage)
- [Carrier Rev A feasibility](hardware/carrier-rev-a/FEASIBILITY.md) — provisional board, enclosure and cost.
- [Preliminary BOM](hardware/carrier-rev-a/BOM-preliminary.csv) — planning estimates, not purchase orders.
- [Slot-aware expansion](hardware/carrier-rev-a/EXPANSION.md) — proposed stacking, discovery, I/O arbitration and clearances.

### Development
- [Repository development instructions](docs/AGENTS.md) — reference maintenance, testing and parity requirements.
- [BASIC firmware integration](firmware/basic/README.md) — interpreter extension notes.

## Getting started

The [programmer's reference](docs/PROGRAMMERS_REFERENCE.md) is the canonical CPU, zero-page, I/O, VRAM and fixed-ROM API map. Update it with every guest-visible change; run `python3 scripts/check_programmers_reference.py` to check for drift.

Native functional emulator: [build and usage](emulator/README.md). It runs BASIC including the existing 17-test regression, defaults to an interactive SDL window, and shares the persistent SD card at `build/sdcard.img` with the updated native Verilator SDL simulator. The tested emulator, shared RTL and board-facing FPGA firmware workloads match; physical hardware qualification remains outstanding. The Verilator instructions below remain valid for the RTL reference. The community preview is deferred by the owner.

## macOS setup and FPGA RTL simulation

See the [native runtime instructions](native/README.md#macos-setup-apple-silicon-or-intel)
for Homebrew dependencies, building and running the graphical Verilator
reference on macOS. After installing Icarus and Verilator, run
`bash native/rtl-test.sh` to test the shared RTL and the board-facing FPGA
top separately. The current FPGA-specific video limitations are tracked
in the [programmer's reference](docs/PROGRAMMERS_REFERENCE.md#12-compatibility-and-maintenance).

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

Run executables from the repository root so relative ROM and SD preload paths resolve. SDL requires a graphical session (WSLg on WSL2). The smoke test checks bounded execution, not functional correctness. Interactive SDL defaults to the shared persistent `build/sdcard.img`; headless and bounded/scripted runs use a fresh volatile card unless `--sd-image` is specified. All diagnostic subsystem switches default to ON.

For subsystem benchmarks, run `bash native/benchmark-isolation.sh` or `bash native/benchmark-geometry.sh`. Record the Verilator version and machine alongside results.

The published ROM boots MGK BASIC. The splash identifies the firmware build. See [native runtime notes](native/README.md) for details.

The simulator includes a volatile FAT16 SD card with preloaded TESTS and GRAPHICS directories. Try:

```basic
CHDIR "TESTS"
CATALOG
LOAD "ALL.BAS"
RUN
```

DEMO launches destructive standalone diagnostics, not the old graphics menu. Reset returns to BASIC; the previous program is lost. Archived showcase sources remain in program.asm and demos/; they are not the active boot firmware and may require migration before standalone use.

## Current architecture

| CPU address | Size | Function |
|---|---:|---|
| $0000–$BEFF | 48,896 bytes (47.75 KiB) | Unbanked RAM |
| $BF00–$BFFF | 256 bytes | I/O |
| $C000–$DFFF | 8 KiB | Selectable ROM bank |
| $E000–$FFFF | 8 KiB | Fixed ROM |

Physical firmware capacity is 128 KiB: fifteen selectable banks (0–14) plus fixed ROM. Bank 15 and invalid selections read $EA in the banked window. $BFFD selects the bank; reset selects 0. Boot uploads the font from bank 0 $D800–$DFFF, then selects BASIC bank 1. Bank 2 contains SD/FAT16 firmware. Banks 3–5 contain the diagnostic image copied to RAM at $4000. Banks 6–14 are reserved. Fixed ROM contains console, KERNAL, interrupt dispatcher and BASIC extensions. See [ROM map](docs/ROM_MAP.md) for generated allocation. CPU-mapped banked RAM was removed; BPEEK/BPOKE tokens are reserved, not usable expansion commands.

| I/O range | Current use |
|---|---|
| $BF80–$BF8F | Interrupt controller |
| $BF90–$BF9F | Four hardware timers (initial RTL, unvalidated) |
| $BFF0–$BFF4 | VRAM pointer, data, increment |
| $BFF5 | Video mode |
| $BFF6 | Legacy video arm bits (no longer routed to CPU IRQ/NMI) |
| $BFF7 | Raster compare line |
| $BFF8–$BFFA | Browser keyboard FIFO |
| $BFFB–$BFFC | SD SPI data/control |
| $BFFD | ROM bank |
| $BF00–$BF35 | Direct browser extended video registers |
| $BFFE–$BFFF | Reserved |

Other I/O is currently unassigned; planned ranges are documented in [the roadmap](docs/ROADMAP.md). Do not switch ROM banks from code executing in the banked window. Firmware workspaces at the top of RAM are reserved; use the interpreter's memory limit rather than assuming all physical RAM is free.

## Video

256×240 visible pixels, 256 KiB independent VRAM, 256 RGB palette entries (8 bits per channel), 32×30 tile grid, 64 hardware sprite descriptors. The output is ABGR (0xFFBBGGRR). The native RTL and FPGA renderer implement programmable map bases, scrolling, raster split, sprite flips/priority, sticky collision flags and rectangular blitter. FPGA regression and physical qualification remain separate.

VRAM pointer is 18 bits: $BFF0 low, $BFF1 middle, $BFF2 high (bits 1:0). $BFF3 reads/writes and advances by $BFF4 (zero means 256). Pointer wraps at $40000. $BFF5 selects bitmap (0), 1bpp tile (1), 2bpp tile (2). BASIC MODE 0 uses bitmap base $10000; MODE 1 restores console maps at $04000/$04400/$04800 and font $05000. Hardware reset defaults differ from BASIC configuration.

| VRAM region | Purpose |
|---|---|
| $3F900–$3FCFF | 64 × 16-byte sprite descriptors |
| $3FD00–$3FFFF | 256 × 3-byte RGB palette |
| Below $3F900 | Programmable framebuffer, maps, glyphs and scratch |

Sprite descriptor offsets 0/1 X/Y, 2–4 glyph pointer, 5 flags (enable, expand X/Y, 2bpp, browser flip X/Y and background priority), 6–8 colors. Pixel zero transparent; lower sprite number wins. BASIC autonomous movement/animation manages eight slots at $BB00–$BB7F, not all 64 hardware sprites. It runs on vertical blank IRQ, not NMI.

## Extended video registers (browser backend)

Extended register index $00–$35 maps directly to CPU address $BF00–$BF35. $BF36–$BF3F and $BFFE–$BFFF are reserved. Base addresses are little-endian, high byte uses bits 1:0. Reset restores legacy addresses.

| Index (hex) | Function |
|---|---|
| 00–02 | bitmap_base |
| 03–05 | char_base |
| 06–08 | fg_base |
| 09–0b | bg_base |
| 0c–0e | color2_base |
| 0f–11 | color3_base |
| 12–14 | glyph_base |
| 15–16 | X scroll (11 bits) |
| 17–18 | Y scroll (11 bits) |
| 19 | Tile map width (0 = 256) |
| 1A | Tile map height (0 = 256) |

Bitmap wraps at 256x240; tile coordinates wrap at programmed map dimensions. Software must allocate nonoverlapping map regions. Sprite flags bit 4 flips X and bit 5 flips Y. These changes are browser RTL only; FPGA parity and execution testing remain outstanding.

## Section 2 additional video controls (browser RTL)

Extended index $1B selects split scanline; $1C bit 7 enables split, bits 1:0 select mode at and below that line. Sprite flag bit 6 places sprite behind opaque background (nonzero bitmap index or nonzero tile glyph code). Sprite priority is resolved before background masking. $1D–$24 read sticky sprite collision bits, bit 0 of $1D is sprite 0. Write $25 bit 0 to clear all collisions; bit 1 enables level IRQ while any collision is set. Collisions count opaque sprite overlap regardless of background priority.

Blitter: $26 write bit 0 starts, bit 1 selects fill (otherwise forward copy); read bit 0 busy. $27–29 source, $2A–2C destination, $2D–2E width, $2F–30 height, $31–32 source stride, $33–34 destination stride, $35 fill byte. All multibyte values little endian; addresses wrap at 256 KiB. Zero dimensions do nothing. CPU VRAM accesses take precedence; overlapping copies are forward only. Parameters latch on start. Poll busy before starting another operation. Both RTL backends implement this interface; FPGA copy uses three system clocks per byte when unblocked and fill one. Poll busy; physical timing closure remains outstanding.


## Interrupts

Both tops route vertical blank and raster compare to the 32-source controller; browser also routes collision. $BF80–83 pending, $BF84–87 enable, $BF88–8B write-one-to-clear, $BF8C lowest enabled pending source or $FF, $BF8D global enable bit 0. CPU IRQ is active high. Events latch even when masked; set wins over acknowledgement. KERNAL dispatches through 32 RAM pointers at $BBC0–$BBFF; handlers return RTS. Source 0 runs sprite service, source 1 raster, source 7 browser collision. Other sources are reserved for planned peripherals. NMI currently disconnected from CPU pending RESTORE implementation. See firmware/INTERRUPTS.md.

## BASIC and storage

Microsoft OSI-derived BASIC with console, CLS, COLOR, LOCATE, VPOKE/VPEEK, MODE, PLOT, LINE, SCROLL, BLIT, SPRITE, SPRMOVE, SPRANIM, SPRSTOP, SPRBUSY, GET$ and DEMO. FAT16 commands: CATALOG, LOAD, SAVE, DELETE, MKDIR, CHDIR, RMDIR. Use 8.3 names. FORMAT is not implemented. Browser SD is volatile; FPGA exposes physical SPI pins. Physical card operation is not validated. Keyboard is polled; cursor-key mapping and case handling remain limited. See the BASIC reference for syntax and caveats.

## Build and test

The canonical firmware build uses Python and cc65 (ca65/ld65), with a disposable upstream Microsoft BASIC checkout:

```sh
git clone https://github.com/mist64/msbasic.git /tmp/msbasic
python3 build_basic.py /tmp/msbasic
python3 build_sd_tests.py basic_build/sd_tests_init.vh
```

The build script modifies the upstream checkout; upstream revision is not pinned. Outputs in basic_build/ include rom.hex (16 KiB base/fixed image), rom_init.vh, rom_banks_init.vh (additional banks), ROM_MAP.md and build identification. GitHub Actions builds and publishes generated firmware to main. Do not use the historical build_rom.py showcase workflow to replace the current firmware.

RTL CI assembles firmware, generates SD preload, compiles browser and FPGA tops, runs ROM bank, IRQ and video testbenches and Verilator lint. See Actions for actual results.

Runtime baseline: build 116.1 passed existing six DEMO checks and 17 master BASIC assertions. Expanded IRQ/sprite DEMO passed IRQ delivery, movement, animation and VRAM X; two readback checks failed because console output changed the VRAM pointer. Diagnostic fix committed; rerun pending. Separate disk, keyboard, visual rendering and physical FPGA tests are not covered by that pass. See tests/REGRESSION.md.

## FPGA and future work

### FPGA backend (experimental)

Use `6502_fpga.v` and select `top_fpga` as synthesis top. The original
`6502_simulator.v` remains the browser entry point. Supply phase-related
system clock clk and fast_clk at 16 times the pixel rate, with timing constraints
for both clocks. Default FPGA PIXEL_DIV=4 gives approximately 19.43 MHz system, 4.86 MHz pixel and 77.72 MHz renderer at 60 Hz. Browser default PIXEL_DIV=1 preserves host capture compatibility.
The FPGA backend separates general VRAM, descriptor bytes and RGB palette,
uses synchronous dual-clock general VRAM accesses, and prepares both
background and sprite lines in alternating four-lane buffers. Sprite glyph
fetches may address any VRAM region. At most 33 tile cells (18 fetch clocks/cell in 2bpp) per scrolled line, 256 clear clocks, 256 tile pixel clocks, 64 expanded sprites (20 clocks each) and line setup/completion fit the 4944-clock schedule by construction; CI verified the full overlap case and five scanlines against native RTL. Background controls are sampled one line ahead; palette remains live. The board top exposes the same logical keyboard FIFO handshake and external RESTORE. The physical MCU USB adapter and full BASIC boot on the board-facing top remain qualification work.
This is an experimental RTL implementation, not a verified board bitstream.
PLL, board constraints, VGA timing adaptation, clock-domain timing checks,
synthesis and simulation are still required.


Next: finish IRQ regression, four timers, RESTORE, REU main RAM DMA, asynchronous VRAM DMA, graphics command processor, KERNAL threads, sound and game/world physics. Physical motherboard, flash-loaded protected firmware RAM, POST and hardware debugger remain planned. [The roadmap](docs/ROADMAP.md) records scope and checkpoints; no claim of physical hardware validation.

Timer diagnostics: DEMO H checks masked pending bits; 0–3 check one-shot IRQ delivery. RTL CI also checks periodic operation and priority. Validation pending.

Development versioning: 1.<CI run number> (optional .<attempt> for reruns); local builds use 1.<UTC timestamp>. Major version 2.0 is reserved for the first release.

Phase 1 IRQ API and timers: see firmware/INTERRUPTS.md. RESTORE uses raw browser key $1C or externally debounced FPGA restore_n; deferred BASIC STOP, not a hard reset.

DEMO IRQ API regression: J install, E enable/deliver, D disable/masked pending, N invalid source, Z source 31 boundary.

DEMO output is paginated; press any key at the continuation prompt.

DEMO final page shows decimal executed/passed/failed totals and T result; 24 current checks.

Phase 2 REU standalone controller and proposed register map: [REU](firmware/REU.md). Not yet connected to CPU I/O.

REU DMA and separate bus arbiter are connected in both RTL tops (validation pending); see [REU specification](firmware/REU.md).

DEMO adds RA–RL (12 REU checks): register readback, capacity exponent 18–24, RAM-to-REU, REU-to-RAM, round trip, fill, 64 KiB crossing, invalid REU address, I/O and ROM rejection, CPU register/carry resume, delivered IRQ3, masked pending/W1C. Expected total 36. Uses scratch RAM A200/A300 and overwrites REU bytes 0–15 and FFF8–10007. Reset exits. CI and browser runtime pending; polling is bounded only while CPU runs, not if arbiter deadlocks.

Phase 2 asynchronous fill: REU busy separated from main RAM request; command $82 runs without grant in both tops, with existing completion IRQ and busy write protection. RTL test verifies no main RAM request/write/grant during fill. DEMO RM checks CPU observes busy during 256-byte fill and then completion; expected total 37. CI/browser pending. REU↔VRAM DMA remains next; no new VRAM commands in this commit.

Phase 2 VRAM DMA candidate: commands $83 VRAM→REU and $84 REU→VRAM; BFC9 low two bits extend BFC2/3 to 18-bit VRAM address. Both video controllers arbitrate their existing CPU byte port, CPU data access wins, DMA wins over browser blitter, renderer uses separate fetch path. No main RAM grant for video DMA. Range validation rejects crossing VRAM end; synchronous read handshake and standalone round-trip/backpressure tests added. CI, integrated video arbitration tests, DEMO and physical FPGA validation pending. Concurrent writes to visible graphics can tear; no automatic vblank synchronization.

DEMO adds DA–DJ (10 VRAM DMA tests, expected total 47): high address register, VRAM→REU across 64 KiB, REU→VRAM, byte verification, both directions reject VRAM overflow, CPU observes busy during 256-byte reads/writes, full 256-byte data verification, CPU VRAM pointer/increment preservation, concurrent CPU VRAM writes/readback, IRQ3 completion. Destructive scratch VRAM $1FFF8–$20007, $30000–$300FF, $31000–$310FF, $32000–$3200F; REU $0200–$02FF. No palette/descriptor writes. CI/browser pending; physical FPGA unverified. Concurrent CPU access test does not measure renderer timing or blitter fairness.

Browser acceptance: user confirmed DEMO 47/47 passed. Added GRAPHICS/DMASHOW.bas, automatically included in preloaded FAT16 GRAPHICS directory. Four 256×240 8bpp images generated once in VRAM, saved by command $83 into four 64 KiB REU slots, then repeatedly displayed by command $84 (61440 bytes each). CPU updates palette entry 255 during DMA, polls completion and checks status; any key during playback exits and restores original palette/text mode. Destructive to REU $00000–$3EFFF (four slots, 4 KiB gaps) and visible bitmap. Requires 256 KiB REU, browser runtime and build validation pending; no vblank synchronization, so visible transfer sweep/tearing possible. Run CHDIR "GRAPHICS", LOAD "DMASHOW.BAS", RUN from root.

BASIC DMA candidate: REUSAVE ram,reu,length; REULOAD reu,ram,length; REUVSAVE vram,reu,length; REUVLOAD reu,vram,length; REUFILL reu,length,value; REUWAIT; REUBUSY(), REUSTATUS(), REUSIZE(). Length 1–65536, hardware validates end addresses, busy start/error produces illegal quantity. VRAM/fill asynchronous, RAM stalls. Tokens DC–E4 appended. DMASHOW now uses native commands. CI and browser validation pending; standalone KERNAL API not yet implemented.

BASIC 148 and RTL 213 passed CI. Added TESTS/REU.BAS (10 assertions: capacity, fill, VRAM roundtrip across REU 64K boundary, RAM roundtrip, cross-space copy, busy/wait/status, 65536-byte fill endpoint). Destructive scratch: REU 65528–65543 and 131072–196607, VRAM 196608–196623, RAM $BC00–$BC0F disk workspace; reset after testing. Browser acceptance pending. Direct SD-to-REU loading explicitly parked at user request; next after BASIC acceptance is standalone KERNAL DMA API, then graphics command processor.

## Public KERNAL DMA API
Fixed entries $F012 START (A=0 RAM→REU, 1 REU→RAM, 2 fill, 3 VRAM→REU, 4 REU→VRAM; X/Y=descriptor pointer low/high), $F015 STATUS, $F018 WAIT, $F01B SIZE (A=capacity exponent, bytes=2^A). Descriptor in readable ordinary RAM: host address LMH (high zero for RAM, 0–3 for VRAM), REU address LMH, length LM (zero=65536), fill byte, IRQ enable bit0. Fill ignores host address but descriptor high must be 0–3. START returns A=status bits 0–2, carry set on hardware error, A=1/C set if already busy, A=$80/C set for invalid operation/high byte. STATUS/WAIT return A=status and C set on hardware error; WAIT spins until idle. START preserves caller interrupt mask and zero page $06–07; A/X/Y and other flags volatile. RAM transfers stall CPU, fill/VRAM asynchronous. No reentrancy: serialize DMA ownership across BASIC, application and IRQ handlers; do not call from IRQ. Caller must protect active code, stack and firmware workspace. IRQ source 3 optional. No timeout or cancellation. BASIC continues using existing register interface. DEMO adds KA–KF (53 total) covering fill, RAM readback, roundtrip, invalid operation, status/capacity, invalid RAM range. VRAM API-specific and busy-rejection tests still pending. SD-to-REU remains parked. CI/browser validation pending.

2026-12-02: Build 152 user-confirmed 53/53. Added KG–KJ for public KERNAL VRAM DMA crossing 64K boundaries, full readback, busy rejection preserving configuration, and original fill endpoint verification. Expected DEMO 57/57; validation pending. No clock or hardware changes. SD-to-REU parked; physical FPGA validation outstanding.

2026-12-02: Parameterized pixel timing with integer PIXEL_DIV clock enable. FPGA top default 4, browser top default 1 for capture compatibility; video modules default 1. CPU, REU, timers, SPI, VRAM CPU port and blitter continue on system clock. Raster/vblank events remain single system-cycle pulses. FPGA target 19.43 MHz system, 4.86 MHz pixel, 77.72 MHz renderer; phase-related clocks required. Timer/SPI wall-clock rates scale with system clock; firmware timing audit and physical constraints pending. Video RTL regression now exercises divider 4 and checks exact raster counter progression. Browser 57-test regression and CI pending; no claim of faster browser playback. SD-to-REU parked.

2026-12-02: GDC phase 1 browser RTL: separate mgk_gdc module, asynchronous inclusive Bresenham line on 256x240 8bpp surface. BF36 status busy/done/error bits 0/1/2, write bit0 START, bits1/2 W1C. BF37–3E X1,Y1,X2,Y2,color,base LMH. Coordinates unsigned 0–255; y>=240 skipped, entire surface must fit below sprite descriptors. CPU > REU > existing blitter > GDC priority, no CPU pointer mutation. Parameters latched at start; busy start sets sticky error without interrupting active line. RTL tests diagonal and reverse horizontal; clipping, contention, busy rejection, IRQ, BASIC/KERNAL integration and FPGA wiring pending. Fixed browser sprite processing to run once per raster position with divided pixel timing. CI pending; browser DEMO baseline 57/57. SD-to-REU parked.

2026-12-02: GDC line integrated into both tops (FPGA legacy video still lacks other extended registers). BF3F IRQ enable bit0 latched on START, completion pulse PIC source4. KERNAL F01E START X/Y pointer to nine bytes X1,Y1,X2,Y2,color,base LMH,IRQ enable; F021 WAIT, F024 STATUS return A bits0–2 and carry on error; START rejects busy A=1/C set, preserves interrupt mask and ZP06/07. BASIC LINE now synchronous hardware on $10000, existing coordinate validation retained. TESTS/GDC.BAS expects PASS9 FAIL0; GRAPHICS/GDC.BAS visual radial lines, key returns text. Standalone RTL checks stall, busy rejection, latched color, clipping, IRQ and invalid surface; existing video tests cover actual VRAM. CI/browser/physical acceptance pending; no polygon/rectangle commands yet. SD-to-REU parked.

2026-12-02: GDC incremental extension: BF36 START bit0 plus opcode bits5:3 (0 line,1 outline rectangle,2 filled rectangle,3 REU list). List pointer BF37–39, byte budget BF3A–3B (nonzero); records opcode 0–2 plus eight existing coordinate/color/base bytes, FF terminator. REU fetch stalls while DMA busy; out-of-capacity and exhausted budget error. Caller must not modify list during execution. Both tops wired. Existing tests adapted; new rectangle/list tests, polygon engine and CPU-level API diagnostics still pending. CI/browser acceptance pending. Physical REU read-port synthesis not validated.

2026-12-02: Polygon rasterizer revision: closed Bresenham edges for both polygon types; filled polygons compute one intersection per active edge per scanline, toggle a 256-bit crossing mask, then sweep parity across the row. Concave even-odd fill, clipped to visible rows, boundary drawn separately. Unsigned division/modulo currently combinational; FPGA timing/resource and browser compatibility pending. Existing command ABI retained. Dedicated KERNAL API extension and diagnostics still pending.

2026-12-02: KERNAL F027 GDC_SUBMIT A=0 line,1 rectangle,2 filled rectangle,3 REU list; XY points to existing nine-byte descriptor (list: pointer LMH, budget LM, three reserved bytes, IRQ enable). F01E remains line-only. Invalid opcode A=$80/C set, busy A=1/C set. Added DEMO GA rectangle/IRQ pending/readback and GB invalid opcode (59 expected total). CI and browser validation pending.

Framebuffer management (implementation, validation pending): GDC opcode 6 CLEAR uses existing descriptor color/base, ignores coordinates, writes 61440 bytes asynchronously. F027 accepts A=6 (4/5 list-only). $BFFF write $80|page (0–2) queues aligned bitmap page at vblank; read bit7 pending, bit6 done, bit5 override, bits1:0 active page. Write $40 when idle restores legacy base immediately. Requests while pending ignored. Wait for GDC completion before requesting flip. $BFFE remains reserved for border. FPGA physical validation pending.

SD framebuffer smoke tests: GRAPHICS/CLEAR.BAS checks first/middle/last pixel and adjacent guard; GRAPHICS/FLIP.BAS checks two cleared pages and six vblank flip completions with bounded polling and visible color alternation. Placed in GRAPHICS because TESTS directory is at its single-cluster capacity. Validation pending.

GRAPHICS/POLYANI.BAS: rotating filled quadrilateral, REU list CLEAR + FILLPOLY + END, alternating bitmap pages 1/2 after GDC completion and vblank flip acknowledgement. Any key exits; bounded polling detects errors. BASIC trigonometry generates vertices; hardware math acceleration remains future work. Runtime validation pending.

Math accelerator BFB0–BFBF: operands A/B little endian offsets 0–3, product little endian 4–7, angle 8–9 (65536 units/turn, upper 8 bits used), signed Q8.8 sine/cosine offsets 10–13. Write offset14 command 0 unsigned multiply, 1 signed multiply, 2 trig; results latched on write clock. Read offset14 zero (no busy), offset15 capability 7. Q8.8 multiplication returns full Q16.16 product; caller shifts as needed. Both tops wired. Memory-mapped assembly interface; dedicated KERNAL wrappers and regression validation pending.

GRAPHICS/BENCH.BAS provides wall-clock comparison stages (100 BASIC trig pairs, 100 hardware trig pairs including register reads, 10 GDC clears); hardware cycle timing and native benchmark remain pending.

Benchmark cycle counter $BFE8–$BFEB: write zero to reset running 32-bit system-clock counter; write nonzero to latch snapshot; read four little-endian snapshot bytes. Wraps at 2^32 cycles. BENCH.BAS reports cycles and equivalent milliseconds at nominal 19.42992 MHz, including BASIC loop/register overhead, not host wall time. Both tops implemented; validation pending.



Integrated iterative divider commands 3/4/5, geometry.inc Q8.8 math helpers, DIVHW.BAS regression. SD builder now chains directory clusters. Full 3D geometry and stage profiling still pending.


Temporary native/replay benchmarks retired; MODE accepts only 0–2, bank 6 reserved again. BFEC pixel divider and BFE8–EB cycle counter retained. Geometry library adds checked signed Q8.8 projection component and translation; full transforms, clipping, culling and sorting pending.

GRAPHICS/CUBE.BAS: reference solid cube demo using BASIC floating-point Y/X rotations, camera translation, perspective projection, projected winding culling, descending face depth sort, REU GDC filled polygons and double buffering. Camera depth fixed at 5 with unit cube so near plane never crossed; clipping and native 3-axis library still outstanding. Demo uses A000 scratch and REU offset zero. Runtime validation pending.

CPU speed control: $BFED read/write literal 1,2,4,8 MHz; reset 8; other writes ignored. Fractional RDY cycle enables at nominal system rate 4857480*PIXEL_DIV; browser divider now 2 (9.71496 MHz system), FPGA remains 4 (19.42992 MHz). CPU bus strobes gated with same enable; DMA, video, timers, SPI and cycle counter remain system-clocked. Rates are average cycle throughput before DMA stalls, not uniform physical clock periods. Physical timing closure and browser validation pending. GRAPHICS/CPUSPD.BAS checks readback and invalid writes; RTL cpu_speed_tb checks enable counts.
