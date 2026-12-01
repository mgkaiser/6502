# 65C02 simulator

## Program memory map

The 65C02 program address space is split between RAM, I/O, and ROM:

| CPU address range | Size | Device | Access |
|---|---:|---|---|
| `$0000-$7FEF` | 32,752 bytes | Program RAM | Read/write |
| `$7FF0-$7FFF` | 16 bytes | Memory-mapped I/O registers | Read/write |
| `$8000-$BFFF` | 16 KiB | Switchable ROM | Read-only |
| `$C000-$FFFF` | 16 KiB | Fixed ROM | Read-only |

The sixteen I/O registers overlay the corresponding locations in the RAM
address window; accesses to those addresses go to the I/O registers instead
of the underlying RAM.

## Video chip

`video_chip.v` encapsulates the video timing generator, VRAM and palette lookup,
CPU register interface, address pointer and auto-increment logic, and ABGR output.
Its bus interface is `cs` (active high), `reg_addr[3:0]` (local register offset),
`we` (high for write, low for read), `din[7:0]` and `dout[7:0]`, plus clock and reset.
The top-level module decodes `$7FF0-$7FFF` and selects the chip; the video chip
itself does not depend on the CPU address map.

## VRAM I/O registers

The 65C02 accesses the independent 256 KiB VRAM through an 18-bit address
pointer and a byte-wide data port:

| CPU address | Register | Meaning |
|---|---|---|
| `$7FF0` | Address L | VRAM address bits 7:0 |
| `$7FF1` | Address M | VRAM address bits 15:8 |
| `$7FF2` | Address H | VRAM address bits 17:16 in bits 1:0; upper six bits read zero and writes are ignored |
| `$7FF3` | Data | Read or write VRAM at the current pointer |
| `$7FF4` | Advance | Pointer increment after each data access |
| `$7FF5` | Display mode | Bits 1:0: 0 = bitmap, 1 = 1bpp tiles, 2 = 2bpp tiles, 3 = reserved (bitmap fallback); upper bits read zero and writes ignored |
| `$7FF6` | Interrupt enable | Bit 0 NMI, bit 1 IRQ; each clears on trigger |
| `$7FF7` | IRQ scanline | 0–239; 240–255 never match |
| `$7FFB-$7FFC` | Undefined | Reads return $FF; writes ignored |
| `$7FFD` | ROM bank | Read/write bits 2:0; reset 0 |

Write the low, middle and high address bytes before accessing the data register.
A data-port read or write accesses the byte at the current VRAM pointer and
then advances the pointer by the advance register. An advance value of zero
means 256 bytes. The address registers always report the current pointer,
including the value after an automatic advance. The pointer wraps at 256 KiB ($3FFFF to $00000); auto-increment carries across all three address registers.

The advance register resets to 1. The address pointer resets to zero.
Display mode resets to bitmap (0).

## Video memory layout

VRAM is a separate 256 KiB dual-port memory in `vram.v`. The video timing
generator supplies `hpos` and `vpos`, which address the framebuffer
directly.

| VRAM address range | Size | Purpose |
|---|---:|---|
| `$00000-$0EFFF` | 61,440 bytes | Bitmap framebuffer, reused for tile maps and glyphs in tile modes |
| `$0F000-$3F8FF` | 198,912 bytes | General-purpose VRAM |
| `$3F900-$3FCFF` | 1,024 bytes | 64 sprite descriptors |
| `$3FD00-$3FFFF` | 768 bytes | Shared 256-entry RGB palette (all modes and sprites) |

The pixel address is row-major: `{2'b00, vpos[7:0], hpos[7:0]}`. Each pixel byte is
an 8-bit palette index. Palette entries are three consecutive bytes in
red/green/blue order, with 8 bits per channel:

- Red: `$3FD00 + (index * 3)`
- Green: `$3FD01 + (index * 3)`
- Blue: `$3FD02 + (index * 3)`

The saved bitmap demo initializes the 256-entry RGB palette and fills the
framebuffer with one successive palette index per scanline. It then redraws the
240-row framebuffer with a one-index offset on each pass, creating a software-driven
upward scroll that wraps through all 256 palette entries. The palette uses a smooth six-stage RGB colour-wheel gradient.
The top-level `rgb` output is 32-bit ABGR (`0xFFBBGGRR`), with alpha
always $FF (fully opaque), including black during blanking.

The display read port is asynchronous. The CPU read port is synchronous and
the CPU write port updates VRAM on the clock edge.

## Tile mode

Write 1 to CPU register $7FF5 to enable tile mode, or 0 for bitmap mode.
Tile mode displays 32 columns by 30 rows of 8x8 monochrome glyphs with
independent 8-bit foreground and background palette indices per cell.

| VRAM range | Bytes used | Purpose |
|---|---:|---|
| $00000-$003BF | 960 | Character map |
| $00400-$007BF | 960 | Foreground map |
| $00800-$00BBF | 960 | Background map |
| $01800-$01FFF | 2048 | 256 writable glyphs, 8 bytes each |
| $3FD00-$3FFFF | 768 | Shared RGB palette |

Map offset = row * 32 + column. Glyph address = $01800 + character * 8
+ glyph row. Bit 7 is the leftmost pixel; set bits select foreground,
clear bits select background. Map padding is unused by the renderer.
The maps and glyphs overlap bitmap memory; switching modes does not clear
or copy VRAM. Software must initialize maps, glyphs and palette before
displaying tiles. The saved 1bpp tile demo initializes 32 custom glyphs, all three maps and the palette.

## 2bpp tile mode

Mode 2 uses the same character map and glyph addresses as mode 1.
Each glyph row encodes four pixels in bits 7:6, 5:4, 3:2, 1:0, left to right.
Each pixel is doubled horizontally, retaining the 32x30 cell grid.

| Pixel value | VRAM map range |
|---|---|
| 0 | $00800-$00BBF (background) |
| 1 | $00400-$007BF (foreground) |
| 2 | $00C00-$00FBF |
| 3 | $01000-$013BF |

Each map contains 960 independent 8-bit palette indices. Glyph definitions
remain at $01800-$01FFF. The saved 2bpp tile demo initializes all five maps,
32 glyphs and the shared palette before selecting mode 2.

## Video interrupts

Both sources reset disabled. Write $01 to $7FF6 to arm NMI, $02 to arm
IRQ, or $03 to arm both. Read $7FF6 for current arm bits. NMI pulses at
entry to scanline 240; IRQ triggers at entry to the visible scanline
specified by $7FF7. Each arm bit clears automatically on trigger.
IRQ is held pending until CPU vector acceptance (or a control write
with bit 1 clear), so masked IRQs are not lost. CPU IRQ and NMI inputs
are active high in this core. Software must clear the CPU I flag to
accept IRQ. Re-arming on the same scanline does not retrigger.
Both tile demos use the relocated glyph base $01800.

## Sprites

64 descriptors at $3F900-$3FCFF, 16 bytes each. Offsets 0/1 are X/Y,
2/3/4 are little-endian 18-bit glyph pointer (upper six bits ignored),
5 is flags (bit 0 enable, 1 expand X, 2 expand Y, 3 2bpp),
6/7/8 are palette indices for pixel values 1/2/3; 9-15 reserved.
Pixel zero is transparent. Sprite 0 wins overlap. Sprites clip at screen
edges and overlay all background modes. Glyphs are eight bytes, MSB first.
Reset clears all sprite enable flags. Palette moved to $3FD00-$3FFFF.
The archived sprite demo uses four moving sprites over a fixed 2bpp tile
background, paced by the one-shot vertical blank NMI. Build the previous
2bpp demo with python build_rom.py demos/tile2_demo.asm.

## Building the ROM

The default `program.asm` is the video showcase. The original sprite demo is saved as `demos/sprite_demo.asm`. Run `python build_rom.py demos/bitmap_demo.asm` for the bitmap demo, `python build_rom.py demos/tile_demo.asm` for the 1bpp tile demo, `python build_rom.py demos/tile2_demo.asm` for the 2bpp tile demo, or `python build_rom.py demos/sprite_demo.asm` for the sprite demo.

Run `python build_rom.py` from the repository. This assembles `program.asm` into `rom.hex` (32 KB) and `rom_init.vh` (direct Verilog initialization). Select `6502_simulator.v` as the main file in 8bitworkshop. No browser assembler or `$readmemh` is required. Rebuild after editing assembly.

Standalone demo reset enters `$8000`; NMI and IRQ/BRK execute RTI at `$FFF8` and `$FFF9`.

### Sprite scanline compositor

Two 256-pixel overlay buffers alternate by raster line. At horizontal clock 0 the next buffer's validity bits are cleared; clocks 1–256 render sprites 63 down to 0, four pixels per clock. Transparent pixels never overwrite earlier sprites. Full 9-bit raster coordinates prevent blanking aliases and prepare line 0 during line 261. Sprite changes are sampled during preparation of the next line. The background and palette remain live. This reduces descriptor/glyph read replication, but the asynchronous VRAM and four-write-port overlay still require further work for efficient FPGA block RAM inference.

## FPGA backend (experimental)

Use `6502_fpga.v` and select `top_fpga` as synthesis top. The original
`6502_simulator.v` remains the browser entry point. Supply phase-related
pixel/CPU clock clk and fast_clk at 16 times clk, with timing constraints
for both clocks. At 60 Hz these are approximately 4.86 and 77.72 MHz.
The FPGA backend separates general VRAM, descriptor bytes and RGB palette,
uses synchronous dual-clock general VRAM accesses, and prepares both
background and sprite lines in alternating four-lane buffers. Sprite glyph
fetches may address any VRAM region. Worst-case 2bpp line scheduling uses
256 clear clocks + 832 tile clocks + 1280 sprite clocks + completion,
well within 4944 clocks. Background and sprite changes are sampled one
line ahead; palette remains live. FPGA lacks the browser keyboard and extended video controls; BASIC console is browser-only.
This is an experimental RTL implementation, not a verified board bitstream.
PLL, board constraints, VGA timing adaptation, clock-domain timing checks,
synthesis and simulation are still required.

## Extended video registers (browser backend)

$7FFF selects an extended register; $7FFE reads/writes its byte. No auto-increment. Base addresses are little-endian, high byte uses bits 1:0. Reset restores legacy addresses.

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

Blitter: $26 write bit 0 starts, bit 1 selects fill (otherwise forward copy); read bit 0 busy. $27–29 source, $2A–2C destination, $2D–2E width, $2F–30 height, $31–32 source stride, $33–34 destination stride, $35 fill byte. All multibyte values little endian; addresses wrap at 256 KiB. Zero dimensions do nothing. CPU VRAM accesses take precedence; overlapping copies are forward only. Parameters latch on start. Poll busy before starting another operation. Browser RTL only; FPGA parity and verification pending.

## Video showcase

The standalone menu offers 11 demos: bitmap, 1bpp tiles, 2bpp tiles, XY scrolling, alternating bitmap pages, raster split, sprite expansion/flipping, collision readback, background priority, rectangle fill, rectangle copy. Collision stage changes sprite color based on bits 0 and 1. Any key returns to the menu. Browser backend only. Sound and standalone peripherals are not implemented. Rebuild using python build_rom.py.

## Automated testing

GitHub Actions runs .github/workflows/rtl.yml on pushes, pull requests and manual dispatch. It assembles all demos, checks the committed ROM representations and demo bank, compiles both tops, runs Verilator lint (warnings reported but nonfatal), and runs the browser video register/blitter/NMI testbench.

Local Linux commands (install iverilog and verilator first):

```sh
iverilog -g2012 -I. -s top -o /tmp/browser 6502_simulator.v
iverilog -g2012 -I. -s top_fpga -o /tmp/fpga 6502_fpga.v
verilator --lint-only -Wno-fatal --top-module top -I. 6502_simulator.v
iverilog -g2012 -I. -s video_tb -o /tmp/video_tb video_chip.v tests/video_tb.v
vvp /tmp/video_tb
```

Current tests do not establish pixel-level rendering correctness, CPU execution of the showcase, FPGA functional parity, or 8bitworkshop WASM compatibility. Add those regressions next. See the Actions tab for actual results.

The active showcase is the root-level `program.asm`. Archived demos live in `demos/`; run `python build_rom.py` to restore the active showcase after building an archived demo.

## Keyboard (browser)

The top module exposes 8bitworkshop keycode[7:0] and keystrobe. A 16-byte FIFO buffers raw seven-bit codes; bit 7 of input indicates pending. $7FF8 reads and consumes a byte, $7FF9 reads 1 when a key is available (0 otherwise), $7FFA write bit 1 flushes FIFO. No keyboard IRQ. The showcase polls for demo selection and exit. Host auto-repeat events may advance multiple stages. FPGA keyboard adapter is not implemented.

## Interactive menu

The standalone demo ROM starts in a 32x30 ASCII menu. Select A–K (case insensitive) for the eleven video demonstrations; any key returns to the menu. ASCII font: 128 eight-byte glyphs at CPU ROM bank 0 $B800, uploaded to VRAM $05000. Menu maps use $04000/$04400/$04800, separate from demo maps. The menu reserves palette indices 254 and 255 temporarily. Keyboard input is polled, not interrupt-driven.

## ROM banking

128 KiB physical ROM: seven selectable 16 KiB banks (0–6) and one fixed 16 KiB region at $C000–$FFFF. Bank 7 reads $EA in the switchable window. $7FFD selects and reads back the bank, reset selects 0. The existing 32 KiB image remains bank 0 plus fixed ROM, with BASIC replacing the fixed reset vector. Optional raw binaries rom_banks/bank1.bin through bank6.bin are linked at $8000 and padded with $EA by build_rom.py; generated rom_banks_init.vh initializes the extra banks. Switch banks only from RAM or fixed ROM; interrupt handlers and their dependencies must be fixed or preserve/restore the bank. Both tops support banking. SPI uses $7FFB–$7FFC.

## Experimental BASIC firmware

The BASIC firmware workflow (.github/workflows/basic.yml) builds an OSI-derived Microsoft BASIC from https://github.com/mist64/msbasic using ca65/ld65. Bank 1 contains BASIC; fixed ROM at $E000 contains the console, with entry points at $FFEB (input), $FFEE (output), $FFF1 (stop check, carry set on break). The font is in bank 0 at $B800–$BFFF; boot uploads it to VRAM before selecting BASIC bank 1. Fixed ROM $D000–$D3FF is free. Program RAM begins at $0300; exclusive memory ceiling is fixed at $7C00 (30975 bytes initially free). Console state is at $0200. Storage commands are not implemented.

The BASIC firmware workflow publishes rom.hex, rom_init.vh and rom_banks_init.vh together to main after successful assembly and RTL compilation. Pull main in 8bitworkshop to boot BASIC. The basic-rom artifact remains available for manual testing. To restore the standalone demo locally, run python build_rom.py; this replaces the generated ROM files. BASIC startup has been observed in 8bitworkshop; interactive execution is not covered by CI. Local build: clone mist64/msbasic into a disposable directory (the script edits that checkout), install cc65, then run python3 build_basic.py /path/to/msbasic. Output is in basic_build/. Upstream revisions are currently not pinned.

### BASIC user guide and extensions

MGK BASIC is derived from Microsoft OSI 6502 BASIC 1.0 revision 3.2, small configuration. The startup questions are bypassed. The 32×30 console uses character, foreground and background maps at $04000/$04400/$04800, font at $05000, black/white palette entries 254/255 and steady block cursor glyph 127 while awaiting input. Input is uppercased; Backspace maps to the original underscore editing code. CR advances lines; the blitter scrolls the screen.

Use numbered program lines, RUN, LIST, NEW, PRINT, GOTO, FOR/NEXT, STOP and CONT. Ctrl+C (ASCII 3) or Esc (ASCII 27) requests BREAK at statement boundaries; CONT uses native BASIC continuation. Ordinary queued keys are discarded during execution; GET is not available in the small configuration. Browser control-key delivery and BREAK/CONT behavior require interactive verification. Reset loses the program. LOAD/SAVE have no storage backend and must not be used. Initial native extensions: CLS, COLOR, LOCATE, VPOKE, VPEEK and DEMO. Native PEEK/POKE can access hardware registers, but changing the ROM bank or console video configuration can disrupt BASIC.

Example: enter 10 PRINT "HELLO", then 20 GOTO 10, then RUN. Press Esc to stop; enter CONT to resume. DEMO launches the standalone showcase; reset returns to BASIC and loses the program.

## MGK extension firmware

See [extension reference](firmware/basic/README.md). Bank 2 contains SD/FAT16 firmware; banks 3–6 are reserved for graphics, monitor, sound and expansion. Fixed BIOS jump entries $FFD0/$FFD3/$FFD6/$FFD9/$FFDC provide CLS/COLOR/LOCATE/DEMO/bankcall. The initial bankcall is non-reentrant and calls entry $8000 only. Runtime verification is pending.

### ROM build identification

The BASIC splash displays MGK BASIC BUILD <run number>.<attempt> for GitHub Actions builds, or a UTC YYMMDDHHMMSS timestamp for local builds. The artifact includes version.txt with the same identifier. The underlying interpreter remains Microsoft BASIC 1.0 revision 3.2.

### Extended character set

Bank 0 $B800–$BFFF contains 256 eight-byte glyphs. BASIC uploads all 2048 bytes to VRAM $05000–$057FF. ASCII lowercase remains at $61–$7A; $7F is the solid cursor. Upper glyphs: $80–$8F quadrant masks (TL/TR/BL/BR bits 0/1/2/3), $90–$AF edge bars (left/right/top/bottom groups of eight), $B0–$BF line junctions (up/down/left/right bits), $C0–$CF stipple patterns, $D0–$DF diagonals and lines, $E0–$EF stripes, $F0–$FF inverse junctions. Use VPOKE into the character map to display upper glyphs; BASIC text output masks bit 7. This is a custom graphics set, not PETSCII encoding. The standalone demo still uploads its original ASCII subset.

## SD storage (initial hardware implementation)

$7FFB is SPI transmit/receive data; $7FFC bit 0 selects the card (write), bit 7 reports busy (read). Wait for busy to clear after each byte. SPI mode 0, MSB first, clock CPU/2. Browser top connects spi_controller.v to sd_card_sim.v, a volatile 4 MiB raw sector store (8192 sectors). FPGA top exposes sd_cs_n, sd_sclk, sd_mosi, sd_miso instead; no simulated storage is synthesized. Physical board needs 3.3 V-compatible interface, pull-ups and pin constraints. The model implements a subset of SDHC initialization and single-sector commands. It initializes with an empty FAT16 filesystem. BASIC storage commands are pending. No persistence across simulator reload. Protocol and browser compatibility not yet verified.

### Bank 2 raw SD driver

Entry JMPs at $8000 init, $8003 read, $8006 write. Call from fixed ROM or RAM with bank 2 selected. LBA is 32-bit little endian at $7CF0; sector buffer $7D00–$7EFF. Carry clear/A=0 success; carry set/A=last response or token on failure. Clobbers A/X/Y. SDHC only, CMD0/8/55/41/58/17/24, bounded card response/token/busy polling, no data CRC validation. $7C00–$7EFF is reserved from BASIC. SPI initialization uses CPU/32, then CPU/2. BASIC storage commands are pending.

### FAT16 foundation

The simulated 4 MiB card initializes as an empty FAT16 superfloppy: 8192 sectors, one sector per cluster, two 32-sector FATs, 512 root entries. FAT starts at LBA 1, root at 65, data at 97. Bank 2 adds $8009 mount and $800C read first root sector, carry clear on success. Mount supports unpartitioned FAT16 volumes with 512-byte sectors, one sector per cluster and 16-bit total sector count; partitioned cards and other cluster sizes are not yet supported. Layout workspace $7C00–$7C0D, BASIC exclusive memory ceiling $7C00, sector buffer $7D00–$7EFF. SPI control bit 1 selects slow clock (CPU/32), cleared after successful initialization; fast clock CPU/2. Root directory traversal, short-name lookup and FAT allocation are implemented; subdirectories, file operations and BASIC commands remain pending. No physical card or runtime verification yet.

## Computer block diagram

![Computer architecture](computer.svg)

## Storage API and formatting plan

| Bank 2 entry | Function |
|---|---|
| $8000 | SD init |
| $8003 | Sector read |
| $8006 | Sector write |
| $8009 | FAT mount |
| $800C | First root sector |
| $800F | FAT get |
| $8012 | FAT set (mirrored) |
| $8015 | Allocate cluster |
| $8018 | Open root iterator |
| $801B | Next root entry |
| $801E | Find short name |

Cluster input $7C10, FAT value $7C12 (both little endian), 11-byte uppercase padded short name $7C20, returned 32-byte directory entry $7C30. All routines return carry set on error. Root iterator only; no runtime validation yet.

Planned BASIC syntax: `FORMAT "YES"` (destructive, explicit confirmation), `LOAD "FILE.BAS"`, `SAVE "FILE.BAS"`, `CATALOG`, `MKDIR "DIR"`, `RMDIR "DIR"`, `CHDIR "DIR"`. FORMAT and root-only CATALOG now have initial BASIC implementations; LOAD, SAVE, MKDIR, RMDIR and CHDIR remain pending. Formatting must determine actual card capacity before writing, reject unsupported layouts, initialize boot sector, both FATs and root directory using the raw sector driver, then remount. Never automatically format physical media. Initial formatter target is the 8192-sector simulated FAT16 layout; real cards require capacity discovery and appropriate geometry. Formatting is not secure erasure.

### Capacity and format implementation

Bank 2 $8021 reads CMD9 CSD v2 and returns a 32-bit sector count at $7C50. $8024 initializes and formats only cards reporting exactly 8192 sectors; other capacities are rejected before writes. FORMAT "YES" invokes this routine via fixed BIOS $FFDF. CATALOG mounts and lists root short entries. Both are experimental and not runtime-tested. Formatting writes metadata only, not secure erasure. Other disk commands remain pending.

## Banked RAM expansion

Both tops now provide 64 KiB physical program RAM: fixed lower 32 KiB (I/O overlays $7FF0–$7FFF), plus two 16 KiB RAM banks mapped at $8000–$BFFF by writing $80 or $81 to $7FFD. Register readback preserves all eight bits. Other values retain legacy low-three-bit ROM selection. Fixed ROM remains $C000–$FFFF. Switch only from fixed ROM or fixed RAM; BASIC memory ceiling unchanged. FORMAT prints I (init), C (capacity), F (format), a dot per eight metadata sectors, M (remount). Runtime verification pending.

### BASIC memory reporting

FRE(0) retains native free conventional memory reporting. FRE(1) and FRE(2) report 16384 bytes each, the currently unallocated banked RAM capacity. Managed arrays and string heaps are not implemented yet; these are capacity reports, not allocation counters. Other arguments retain legacy FRE behavior.
