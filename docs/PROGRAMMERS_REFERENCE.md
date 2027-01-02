# MGK-1 Programmer's Reference

**Reference revision:** 2026-12-31 · KERNAL ABI v1 · 65C02 architecture

This is the canonical guest-programming contract for MGK-1. It describes the
native Verilator RTL reference and distinguishes the independent software
emulator's current implementation from planned hardware. Neither the FPGA
backend nor the native emulator is yet fully qualified against every RTL
feature. Historical notes elsewhere in the repository are useful for rationale,
not a substitute for this map. Addresses are hexadecimal; multi-byte values are
little-endian unless specified. R/W = read/write; W1C = write one to clear.

- [CPU address space](#1-cpu-address-space)
- [Zero page and RAM workspace](#2-zero-page-and-ram-workspace)
- [Complete I/O address map](#3-complete-io-address-map)
- [Video and VRAM](#4-video-and-vram)
- [Interrupts and timers](#5-interrupts-and-timers)
- [REU DMA and geometry](#6-reu-dma-and-geometry)
- [Math accelerator](#7-math-accelerator)
- [Fixed ROM KERNAL ABI](#8-fixed-rom-kernal-abi)
- [Disk and executable files](#9-disk-and-executable-files)
- [BASIC and native application development](#10-basic-and-native-application-development)
- [Emulator build, test and run](#11-emulator-build-test-and-run)
- [Compatibility and maintenance](#12-compatibility-and-maintenance)

## 1. CPU address space

65C02, 16-bit CPU address bus, 8-bit data bus. The selectable virtual CPU rate is
1, 2, 4 or 8 MHz (boot/reset 8 MHz). Changing CPU rate does not change
peripheral/master-clock rates. Actual CPU throughput can be reduced by DMA or
emulation overhead. The native reference defaults to 8 MHz master clock;
physical hardware timing is a separate qualification task.

<!-- cpu-map:start -->
| CPU range | Bytes | Ownership / function |
|---|---:|---|
| $0000–$00FF | 256 | Zero page; BASIC interpreter workspace when resident |
| $0100–$01FF | 256 | Hardware stack |
| $0200–$02FF | 256 | Firmware working page; no general allocation contract |
| $0300–$0300 | 1 | BASIC program-start marker |
| $0301–$BAFF | 47,103 | BASIC program, variables, arrays, strings and free heap |
| $BB00–$BBFF | 256 | Sprite service, deferred RESTORE and IRQ handler table |
| $BC00–$BCFF | 256 | Disk parameter block and firmware scratch |
| $BD00–$BEFF | 512 | SD sector buffer |
| $BF00–$BFFF | 256 | Memory-mapped I/O |
| $C000–$DFFF | 8,192 | Banked ROM window |
| $E000–$FFFF | 8,192 | Fixed ROM, KERNAL jump tables and hardware vectors |

<!-- cpu-map:end -->

Total CPU-visible RAM = 48,896 bytes (48 KiB minus the I/O page). The ROM
contains 15 selectable 8 KiB banks plus one fixed 8 KiB bank = 128 KiB.
The 256 KiB VRAM and default 256 KiB REU are separate address spaces,
not CPU-mapped banks. ROM writes are ignored. Invalid bank selections
read as NOP ($EA) in the banked ROM window; fixed ROM remains accessible.

| ROM bank | Contents / use |
|---|---|
| 0 | Boot/default bank; font at $D800–$DFFF |
| 1 | BASIC at $C000 (cold-entry JMP); interpreter internals not public ABI |
| 2 | SD/FAT16 driver, internal bank-specific entry table |
| 3–5 | Diagnostic/demo payload copied to $4000–$9FFF by K_DEMO |
| 6–14 | Reserved firmware expansion; no standardized application contents |
| 15 / values >14 | Invalid selection |

Fixed ROM includes console and bank trampoline code starting at $E000,
lower KERNAL table $F000–$F045, BASIC extension code/keyword tables above
that, upper KERNAL table $FFD0–$FFF4, and vectors at $FFFA–$FFFF.
Call documented jump-table addresses, not the private implementation
addresses encoded in the jumps. Read $BFFD to save the selected bank;
do not switch ROM banks while executing from $C000–$DFFF. Use fixed ROM
or unbanked RAM for the trampoline. Vectors: $FFFA/B NMI,
$FFFC/D RESET, $FFFE/F IRQ/BRK.

## 2. Zero page and RAM workspace

**No general-purpose free zero-page range is presently guaranteed for an
application returning to resident BASIC.** Do not borrow bytes merely because
they happen to be zero or because a small program works once. Save/restore
any private interpreter state that an application must borrow, and account
for interrupt handlers. Standalone firmware designs that reclaim zero page
need their own allocation and must not resume a corrupted BASIC.

### 2.1 BASIC zero-page map (source-derived)

The ROM builder compiles the Microsoft-derived OSI BASIC configuration
(`ca65 -D osi`). The table is derived from [upstream msbasic](https://github.com/mist64/msbasic)
`defines_osi.s`, `zeropage.s`, `chrget.s` and `rnd.s` with
`CONFIG_SMALL` enabled. It is **not an independently linked symbol-map
certificate for the checked-in ROM**, because the upstream checkout used by
the existing build is not pinned and cc65 is not available in this audit
environment. The shipped bank-1 binary corroborates the CHRGET routine,
its embedded TXTPTR ($C3/$C4), the four-byte seed ($80,$4F,$C7,$52),
and startup's 28-byte copy into $BC–$D7; startup also initializes
LINNUM at $11/$12 with $BB00. The automated check verifies these
anchors without requiring cc65. Treat these symbols as internal implementation details;
future builds should record the exact upstream revision and linker labels.
The current small configuration has four-byte floating-point values
(`BYTES_FP=4`); do not assume the five-byte CBM format. The separate sign
and extension work bytes below are not part of a packed four-byte value.

<!-- zp-map:start -->
| ZP range | BASIC symbols / role |
|---|---|
| $00–$02 | GORESTART |
| $03–$05 | GOSTROUT |
| $06–$07 | GOAYINT; temporarily borrowed and saved/restored by several MGK KERNAL wrappers |
| $08–$09 | GOGIVEAYF |
| $0A–$0C | USR vector / executable hook |
| $0D | Z15 |
| $0E | POSX |
| $0F | Z17 |
| $10 | Z18 |
| $11–$12 | LINNUM / TXPSV |
| $13–$5A | INPUTBUFFER starts at $13; reserve range through next ZP allocation |
| $5B | CHARAC |
| $5C | ENDCHR |
| $5D | EOLPNTR |
| $5E | DIMFLG |
| $5F | VALTYP |
| $60 | DATAFLG |
| $61 | SUBFLG |
| $62 | INPUTFLG |
| $63 | CPRMASK |
| $64 | Z14 |
| $65 | TEMPPT |
| $66–$67 | LASTPT |
| $68–$70 | TEMPST |
| $71–$72 | INDEX |
| $73–$74 | DEST |
| $75–$78 | RESULT |
| $79–$7A | TXTTAB, program base |
| $7B–$7C | VARTAB, simple variables start |
| $7D–$7E | ARYTAB, arrays start |
| $7F–$80 | STREND, bottom of free heap |
| $81–$82 | FRETOP, top of free heap / string storage |
| $83–$84 | FRESPC |
| $85–$86 | MEMSIZ, BASIC top boundary ($BB00) |
| $87–$88 | CURLIN |
| $89–$8A | OLDLIN |
| $8B–$8C | OLDTEXT |
| $8D–$8E | Z8C |
| $8F–$90 | DATPTR |
| $91–$92 | INPTR |
| $93–$94 | VARNAM |
| $95–$96 | VARPNT |
| $97–$98 | FORPNT |
| $99–$9A | LASTOP |
| $9B | CPRTYP |
| $9C–$9D | FNCNAM / TEMP3 |
| $9E–$9F | DSCPTR |
| $A0–$A1 | DSCLEN (JMPADRS aliases $A1) |
| $A2 | Z52 |
| $A3 | TEMP1 / ARGEXTENSION alias (small configuration) |
| $A4–$A5 | HIGHDS |
| $A6–$A7 | HIGHTR |
| $A8 | INDX / TMPEXP / TEMP2 |
| $A9 | EXPON |
| $AA | LOWTR / LOWTRX |
| $AB | EXPSGN |
| $AC–$AF | FAC, floating-point accumulator |
| $B0 | FACSIGN |
| $B1 | SERLEN |
| $B2 | SHIFTSIGNEXT |
| $B3–$B6 | ARG, second floating-point operand |
| $B7 | ARGSIGN |
| $B8–$B9 | STRNG1 (SGNCPR=$B8, FACEXTENSION=$B9) |
| $BA–$BB | STRNG2 |
| $BC–$D3 | CHRGET executable routine; CHRGOT=$C2, TXTPTR=$C3/$C4, CHRGOT2=$C9 |
| $D4–$D7 | RNDSEED (four-byte small configuration) |
| $D8–$FF | No allocation established here; reserved pending exact linked-map audit |

<!-- zp-map:end -->

### 2.2 Firmware RAM

| Range | Ownership |
|---|---|
| $0200–$0203 | Console column, row, current character, page |
| $0204–$0210 | Console/bank/firmware scratch; not public scratch |
| $0211–$021F | Graphics console scratch |
| $0220–$0229 | REU wrapper scratch (addresses, length, operation) |
| $022A–$0268 | BASIC affine wrapper private record (54 bytes) and conversion/REU scratch |
| $0269–$02FF | No public allocation established |
| $BB00–$BB7F | Eight 16-byte BASIC sprite-service records (not the 64 hardware VRAM descriptors) |
| $BB80–$BB83 | Sprite-service scratch |
| $BB84 | Deferred RESTORE request |
| $BB85–$BBBF | Reserved firmware workspace |
| $BBC0–$BBFF | 32 IRQ handler pointers, 2 bytes each |
| $BC00–$BC1F | Disk workspace |
| $BC20–$BC2A | K_NAME83 filename |
| $BC2B–$BC7F | Disk workspace/diagnostics, including banktest $BC70–71 |
| $BC80–$BC81 | K_BUFFER |
| $BC82–$BC83 | K_LENGTH |
| $BC84–$BC8F | Disk workspace |
| $BC90–$BC91 | K_CWD current directory cluster |
| $BC92–$BCAF | Disk/native binary state; $BCA0 mode, $BCA2–A7 header load/entry/length, $BCAC–AF heap bounds |
| $BCB0–$BCEF | Disk workspace |
| $BCF0–$BCFF | SD LBA, command argument, CRC and command scratch |
| $BD00–$BEFF | 512-byte disk sector buffer |

The stack must have sufficient room for nested JSRs, BASIC expression
evaluation and interrupt entry. BASIC strings grow downward from MEMSIZ,
program/variables upward; available bytes change dynamically.
BLOAD/BRUN use only the free heap gap (see section 9).

## 3. Complete I/O address map

The following is the current RTL reference, not a promise that every register
already has an emulator implementation. Reserved registers are not scratch
RAM. Unmapped registers generally read $FF and ignore writes; the miscellaneous
video backing registers can instead retain writes without a defined effect.
High bytes of 18-bit addresses use bits 1:0 only.

The proposed future [slot-aware expansion interface](../hardware/carrier-rev-a/EXPANSION.md) preserves the roadmap reservation $BFD0–$BFDF and proposed PIC source 14. These remain reserved in the current implementation; do not use the proposed relative offsets as a live ABI until implemented and qualified.

<!-- io-map:start -->
| Address | Access | Function |
|---|---|---|
| $BF00–$BF02 | R/W | Bitmap base, LMH |
| $BF03–$BF05 | R/W | Tile character-index map base, LMH |
| $BF06–$BF08 | R/W | Foreground/color 1 tile map base, LMH |
| $BF09–$BF0B | R/W | Background/color 0 tile map base, LMH |
| $BF0C–$BF0E | R/W | Color 2 tile map base, LMH |
| $BF0F–$BF11 | R/W | Color 3 tile map base, LMH |
| $BF12–$BF14 | R/W | Glyph base, LMH |
| $BF15–$BF16 | R/W | Horizontal scroll, 11 bits |
| $BF17–$BF18 | R/W | Vertical scroll, 11 bits |
| $BF19 | R/W | Map width in tiles |
| $BF1A | R/W | Map height in tiles |
| $BF1B | R/W | Split-screen scanline |
| $BF1C | R/W | Split enable bit7, lower-screen mode bits1:0 |
| $BF1D–$BF24 | R | 64 sprite collision bits, sprite n at bit n%8 of byte n/8 |
| $BF25 | R/W | Write bit0 clears collisions; bit1 enables collision event |
| $BF26 | R/W | Blitter: write bit0 start, bit1 fill (else copy); read busy bit0 |
| $BF27–$BF29 | R/W | Blitter source, LMH |
| $BF2A–$BF2C | R/W | Blitter destination, LMH |
| $BF2D–$BF2E | R/W | Blitter width in bytes |
| $BF2F–$BF30 | R/W | Blitter height in rows |
| $BF31–$BF32 | R/W | Source row stride in bytes |
| $BF33–$BF34 | R/W | Destination row stride in bytes |
| $BF35 | R/W | Blitter fill value |
| $BF36 | R/W | GDC status / command: busy, done, error / START, W1C, opcode |
| $BF37–$BF39 | R/W | GDC X1,Y1,X2 or REU list address LMH |
| $BF3A–$BF3B | R/W | GDC Y2,color or REU list byte budget LM |
| $BF3C–$BF3E | R/W | GDC bitmap surface base LMH |
| $BF3F | R/W | GDC completion IRQ enable bit0 |
| $BF40 | R/W | Presentation interval 1–4 frames |
| $BF41 | R/W | Read phase; write snapshots frame/missed counters |
| $BF42–$BF45 | R | Snapshot of VBLANK count, 32-bit |
| $BF46–$BF49 | R | Snapshot of missed scheduled presentation slots, 32-bit |
| $BF4A | R/W | Affine scanout active/pending/error/missed; publish/disable at VBlank; W1C error/missed |
| $BF4B | R/W | Shadow affine texture flags (same encoding as record $07) |
| $BF4C | R/W | Shadow texture key index |
| $BF4D | R/W | Shadow fallback color |
| $BF4E–$BF50 | R/W | Shadow texture VRAM base LMH |
| $BF51–$BF52 | R/W | Shadow source width |
| $BF53–$BF54 | R/W | Shadow source height |
| $BF55–$BF56 | R/W | Shadow source stride |
| $BF57–$BF59 | R/W | Shadow scanline table VRAM base LMH |
| $BF5A–$BF7F | — | Reserved |
| $BF80–$BF83 | R | IRQ pending bitmap |
| $BF84–$BF87 | R/W | IRQ enable bitmap |
| $BF88–$BF8B | W | IRQ acknowledge bitmap, W1C |
| $BF8C | R | Lowest numbered enabled pending source, $FF if none |
| $BF8D | R/W | IRQ global gate bit0 |
| $BF8E–$BF8F | — | Reserved |
| $BF90–$BF93 | R/W | Timer 0: reload L/H, control, count high/reload strobe |
| $BF94–$BF97 | R/W | Timer 1, same layout |
| $BF98–$BF9B | R/W | Timer 2, same layout |
| $BF9C–$BF9F | R/W | Timer 3, same layout |
| $BFA0–$BFAF | — | Reserved |
| $BFB0–$BFB1 | R/W | Math operand A, 16-bit |
| $BFB2–$BFB3 | R/W | Math operand B, 16-bit |
| $BFB4–$BFB7 | R | Math result, 32-bit |
| $BFB8–$BFB9 | R/W | Angle or wide numerator high word |
| $BFBA–$BFBB | R | Sine or wide remainder, 16-bit |
| $BFBC–$BFBD | R | Cosine, 16-bit |
| $BFBE | R/W | Math status / operation command |
| $BFBF | R | Math capability, $7F |
| $BFC0 | R/W | REU busy/done/error; done/error W1C while idle |
| $BFC1 | R/W | REU DMA command (read zero) |
| $BFC2–$BFC3 | R/W | RAM address or VRAM low/mid |
| $BFC4–$BFC6 | R/W | REU byte address LMH |
| $BFC7–$BFC8 | R/W | Transfer length LM (0 = 65,536) |
| $BFC9 | R/W | VRAM address high bits1:0 |
| $BFCA | R/W | DMA completion IRQ enable bit0 |
| $BFCB | R/W | DMA fill value |
| $BFCC | R | Capacity exponent (18 = 256 KiB default) |
| $BFCD–$BFCE | W | Geometry descriptor address LM in REU |
| $BFCF | W | Geometry descriptor high bits1:0; mode/START bits7:2 |
| $BFD0–$BFE7 | — | Reserved |
| $BFE8–$BFEB | R/W | 32-bit master-cycle snapshot; write zero reset, nonzero latch |
| $BFEC | R | Pixel divider (native reference 1) |
| $BFED | R/W | CPU speed, literal 1, 2, 4, 8 MHz; other values ignored |
| $BFEE–$BFEF | — | Reserved |
| $BFF0–$BFF2 | R/W | VRAM pointer, LMH |
| $BFF3 | R/W | VRAM data port, advances pointer on read or write |
| $BFF4 | R/W | VRAM auto-increment (0 means 256) |
| $BFF5 | R/W | Display mode bits1:0 |
| $BFF6 | R/W | Legacy video interrupt enable bits1:0; not the CPU PIC gate |
| $BFF7 | R/W | Raster IRQ compare line |
| $BFF8 | R | Keyboard FIFO, pop byte |
| $BFF9 | R | Keyboard status bit0 nonempty, bit1 BREAK at head |
| $BFFA | W | Keyboard FIFO flush command bit1 |
| $BFFB | R/W | SPI receive/transmit byte |
| $BFFC | R/W | SPI status/control: busy bit7, slow bit1, selected bit0 |
| $BFFD | R/W | ROM bank select |
| $BFFE | — | Reserved (no active border control) |
| $BFFF | R/W | Bitmap page flip / status |
<!-- io-map:end -->

## 4. Video and VRAM

256×240 visible pixels, one 8-bit palette index per bitmap pixel. The native
RTL raster is 309 master pixel clocks × 262 lines, VBLANK begins on line 240.
This gives approximately 98.8 frames/s at the native 8 MHz master clock
and divider 1, not a final FPGA video-timing claim. Native SDL displays
the guest raster independently of the host GPU.

| VRAM range | Ownership |
|---|---|
| $00000–$3F8FF | Application-managed graphics memory; avoid active surfaces/maps |
| $3F900–$3FCFF | 64 × 16-byte hardware sprite descriptors |
| $3FD00–$3FFFF | 256 × 3-byte palette entries in R,G,B order |

Bitmap mode 0: address = base + y*256 + x; surface occupies $F000 bytes.
BASIC `MODE 0` selects bitmap base $10000, resets scroll and switches the
display; it does not clear or populate that bitmap. A freshly initialized
bitmap can therefore be black. BASIC `PLOT x,y,color` writes a single
palette index directly to $10000+y*256+x. BASIC `LINE x1,y1,x2,y2,color`
uses the GDC and waits for completion. `MODE 1` returns to the existing
console maps. The emulator's native framebuffer, direct PLOT and GDC
LINE are tested through the actual firmware, including the original
GRAPHICS/GDC.BAS disk program.
Mode 1: 8×8 1bpp glyph, 8 bytes/glyph, foreground/background tile color
maps. Mode 2: 4×8 logical tile of 2bpp pixels displayed double width
(8 screen pixels), 8 bytes/glyph, four separate color maps.
Each map entry is a byte. Map dimensions and 11-bit scroll offsets are
programmable; a zero map dimension denotes 256 tiles. Tile addresses wrap
at the map dimensions; bitmap scroll wraps at 256×240. Mode 3 is affine scanout. Split mode changes mode at the selected scanline.
BASIC MODE still accepts 0–2; set $BFF5 or the split register directly
to select mode 3. See the affine scanout section below.
Hardware reset defaults: bitmap/character base $00000; foreground
$00400, background $00800, color 2 $00C00, color 3 $01000,
glyph $01800; map 32×30, mode 0. Firmware BASIC sets its own maps and
palette during boot; do not confuse those settings with reset defaults.
VRAM is not generally initialized by RTL reset; sprite enable flags are cleared.
BASIC uses character map $04000, foreground $04400, background $04800,
glyph $05000, and normally a 32×30 console. Do not overwrite these if
returning to BASIC text mode.

VRAM port is 18-bit, wraps modulo $40000, increment default 1; zero
increments by 256. Save/restore address and increment when sharing with
interrupt routines. Palette index n at $3FD00+3*n. Set the pointer before
reading/writing palette or other video memory.

### Sprites

Hardware descriptor $3F900+16*n, n=0..63. X and Y are 8-bit positions.
Descriptor offsets: 0 X, 1 Y, 2–4 image address LMH, 5 flags,
6–8 three nonzero pixel colors; 9–15 reserved. Flags: bit0 enabled,
bit1 expand X, bit2 expand Y, bit3 2bpp, bit4 flip X, bit5 flip Y,
bit6 behind foreground, bit7 reserved. Pixel code zero is transparent;
1bpp uses color 1, 2bpp uses colors 1–3. Lower sprite number has priority.
Sprite images are eight bytes (one byte per row): 8×8 in 1bpp, or
4×8 logical pixels displayed double width in 2bpp. X and Y expansion
independently double the displayed size to 16 pixels in that dimension.
Bits/pairs are MSB-first. Sprites use screen coordinates independent of
background scrolling, clip at the right/bottom edge and do not wrap.
Image row addresses wrap at the 18-bit VRAM boundary. A nonzero pixel
code remains opaque even when its selected palette index is zero.
Bit6 hides the winning sprite behind a nonzero bitmap index, a set
1bpp glyph bit or a nonzero 2bpp glyph pair; it does not reveal an
underlying higher-numbered sprite. All overlapping opaque sprite
pixels collide regardless of background opacity or palette color.

Collisions latch per sprite until cleared via $BF25 bit0; read
$BF1D–$BF24 for the 64-bit bitmap. A collision can set multiple bits
but does not identify the partner of a particular sprite. Bit1 of
$BF25 enables PIC source 7 as a level; pending can latch while masked.
Clear the device condition (or disable the level) before acknowledging
PIC $BF88 bit7, otherwise it reasserts. Disabling a sprite does not erase
its latched collision bits. The native RTL prefetches the next visible
scanline in descending sprite order, four clocks per descriptor.
The functional emulator evaluates these groups at four-clock boundaries,
independently of presentation (including headless). It samples each
group at instruction boundaries and renders a current-VRAM frame snapshot,
not a historical scanline buffer. Raster-sensitive mid-group descriptor
edits and sub-instruction arbitration are not cycle exact.
Sprite-service records in CPU RAM are distinct.
See [BASIC reference](BASIC.md) for firmware animation commands.

### Blitter

Configure source/destination, width, height, and strides ($BF27–$BF34).
Write $01 (copy) or $03 (fill) to $BF26. For fill set $BF35; source
is ignored. Poll bit0 until clear. Zero width or height does not start.
Forward copies are not memmove: choose non-overlapping buffers or a safe
forward-copy order. Strides are the distance from the start of one row
to the next, not extra padding. Addresses wrap at 18 bits.
CPU port has priority, then REU DMA, then blitter, then GDC in the
RTL. The functional emulator implements CPU/blitter/GDC arbitration
at instruction boundaries, including REU video DMA priority on its active
VRAM read/write phase.
Writes to displayed memory may tear. No blitter completion PIC source
is currently wired.

### Drawing controller (GDC)

Write $BF36 = 1 | (opcode << 3) to start; read busy bit0, done bit1,
error bit2. Write ones in bits1/2 to clear completion flags. While busy,
do not reconfigure/submit; a simultaneous new START sets sticky error. Completion IRQ is source 4 when enabled.
Commands 0 line, 1 outline rectangle, 2 filled rectangle, 3 REU command
list, 6 clear whole bitmap. Coordinates X1,Y1,X2,Y2 are bytes; color is
palette index. Base is 18-bit; entire drawing surface must fit below $3F900 (the
reserved descriptor/palette area). Lines/rectangles
clip to visible rows. For list start, set $BF37–39 to REU address and
$BF3A–3B to a nonzero byte budget; keep contents stable until complete.
Records 0/1/2/6: opcode then X1,Y1,X2,Y2,color,base LMH. Polygon list
records 4/5: opcode, count (3–16), three reserved bytes, color, base LMH,
then count XY pairs. Record 7 is the 53-byte affine blit; record 8 is the 65-byte textured triangle described below. FF terminates. The list budget includes the terminator.
Opcode 3 is a submission operation, not a nested list record. Invalid
opcodes, truncated or unterminated lists, invalid vertex count/surface
and REU out-of-range fetches terminate with error. Earlier completed
records are not rolled back. One completion IRQ per whole list (or error),
not per record, with IRQ enable latched on submission. The REU reader
takes two master clocks per byte without contention and waits for DMA
ownership to end before fetching the next byte.

Outline polygons draw closed inclusive Bresenham edges. Filled polygons
use the current RTL's half-open even-odd scan conversion: horizontal
edges are skipped, a crossing is active for y in [lowY, highY), and the
intersection is rounded up to an integer pixel X. Crossing parity
toggles before drawing that pixel. This excludes the right/bottom
boundary of an axis-aligned polygon, partitions shared triangle edges
without gaps/overlap, and supports concave polygons; filled zero-height
polygons draw nothing. Only y=0..239 is visible. Do not assume edge
pixels from an older rasterizer.

**Emulator availability:** Direct GDC commands 0, 1, 2 and 6 and
REU command lists (3) are implemented, including polygon records 4/5.
The emulator advances the registered list reader, setup, edge
quotient/remainder stepping and pixel writes on master clocks, yielding
to CPU/REU/blitter priority. CPU-port accesses still aggregate at
instruction boundaries. Unit tests reproduce the shared RTL
rectangle/triangle/shared-edge/concave/clipping cases, independently
check exact rational polygon coverage, and verify malformed lists,
IRQ, budget and REU contention. The existing TESTS/LIST.BAS passes 5/5;
KERNAL SUBMIT/WAIT/STATUS and GRAPHICS/GDCLIST.BAS are tested.
Automatic scene submission uses the same list rasterizer, preserving
manual GDC configuration and latching the existing GDC IRQ enable.
Direct opcodes 4/5/7 are invalid.

#### Affine indexed-texture blit (list opcode $07)

The opcode is followed by 52 little-endian payload bytes. Total 53 bytes
per record, plus at least a following FF list terminator. No new I/O
register or fixed ROM stub. The existing K_GDC_LIST submit, wait and status
calls and IRQ source 4 remain unchanged. BASIC now provides AFFSRC,
AFFDST, AFFMAT and AFFBLIT (tokens $E8–$EB) to construct and synchronously
submit this record without POKEs. AFFBLIT requires an explicit caller-owned
54-byte REU scratch range; it does not reserve REU invisibly. See
[BASIC affine syntax](BASIC.md#affine-texture-blits).

| Offset | Bytes | Field |
|---:|---:|---|
| 0 | 1 | Flags: bit0 key enable; bits2:1 U address mode; bits4:3 V mode; bits7:5 reserved zero |
| 1 | 1 | Transparent palette index (ignored when disabled) |
| 2 | 3 | Source VRAM base |
| 5 | 2 | Source width |
| 7 | 2 | Source height |
| 9 | 2 | Source stride bytes |
| 11 | 3 | Destination VRAM base |
| 14 | 2 | Destination stride bytes |
| 16 | 2 | Destination surface width |
| 18 | 2 | Destination surface height |
| 20 | 2 | Destination rectangle X, signed |
| 22 | 2 | Destination rectangle Y, signed |
| 24 | 2 | Rectangle width |
| 26 | 2 | Rectangle height |
| 28 | 4 | U0, signed Q16.16 |
| 32 | 4 | V0, signed Q16.16 |
| 36 | 4 | dUdx, signed Q16.16 |
| 40 | 4 | dVdx, signed Q16.16 |
| 44 | 4 | dUdy, signed Q16.16 |
| 48 | 4 | dVdy, signed Q16.16 |

U/V modes: 0 discard, 1 clamp, 2 wrap (power-of-two dimension on the
wrapped axis), 3 invalid. Reserved flag bits must be zero. Source
dimensions 1–1024, destination surface 1–256 by 1–240, rectangle
dimensions 1–1024, each stride at least its surface width. The entire
declared surface envelopes must be non-overlapping and below $3F900;
high six base bits must be zero. Invalid fields stop the list before
writing any pixel of that record, even if the rectangle is fully clipped.
Prior records are not rolled back. A valid empty clipped rectangle succeeds.
Sample coordinate = U0/V0 + local X times horizontal step + local Y times
vertical step; local positions are relative to the **original unclipped**
rectangle. Q16.16 floor, including negative fractions; 48-bit RTL
accumulators. Row-major indexed byte output; key/discard leaves destination
unchanged. Keep source texture and command bytes stable through completion.
No in-place affine copy, filtering or alpha. CPU > REU DMA > legacy blitter > GDC; an accepted texture read is
captured on the next master clock, then opaque writes wait for grant.
The three-clock minimum opaque candidate path is not a physical-FPGA
throughput guarantee. See [AFFINE.md](AFFINE.md) for the detailed contract,
examples, interactive demo and remaining phases.

#### Affine textured triangle (list opcode $08)

Payload 64 bytes; offsets 0–51 identical to $07. Offsets 52,54,56,58,60,62
are X0,Y0,X1,Y1,X2,Y2 signed LE i16 screen coordinates. The original
rectangle bounds the draw/defines U,V plane origin and is clipped to the
destination. Normalized winding with exact integer edge functions at
screen XY: include positive edges and zero on top/left edges (dy<0 or
dy=0,dx>0). Degenerate zero-area triangles reject the record, even when
clipped. Adjacent triangles cover shared edges once. Same status, IRQ,
range checks, address modes and key as $07. A convex quad is two triangles
with software-calculated gradients; piecewise affine, not projective.

#### Scanline affine display (mode 3)

$BF4A read active/pending/error/missed bits 0/1/2/3. Write $01 to publish
the 15-byte shadow descriptor, $02 to disable, both at next VBlank;
$04/$08 W1C error/missed. Simultaneous publish/disable, reserved high
bits, invalid descriptor and writes to shadow while pending set error.
Width/height 1–1024, stride >=width, flags/wrap constraints same as $07.
Source envelope and 3840-byte table must fit below $3F900. Failed
publication retains the active descriptor. The VRAM table has 240
16-byte records in screen Y order: signed LE Q16.16 U0,V0,dUdx,dVdx.
Screen X (not scroll) is used for sampling; the framebuffer base/page
flip does not affect mode 3. A valid unkeyed texel (even index zero)
is opaque; keyed or discarded samples show the fallback color and
allow behind sprites through. Disable retains fallback, reset clears
it. Mode 3 may be used with the existing split. It does not blend
with another background on the same scanline. Board prefetch uses
its independent renderer port; a missed deadline gives a black line
and sticky bit3. C++ uses a functional frame snapshot (no deadline
simulation); native RTL latches row data ahead of scanout. Keep data
stable or double buffer and publish on VBlank. See [AFFINE.md](AFFINE.md).


Page flip: write $80|page (0–2) to $BFFF to queue bitmap base
$00000/$10000/$20000; wait for complete rendering first. Read pending
bit7, done bit6, override bit5 and active page bits1:0. While pending,
new requests are ignored. Write $40 when idle to restore programmed
bitmap base. $BF40 controls presentation interval 1–4 (reset 1);
accepted writes rephase and reset missed count. At scheduled VBLANK a
queued page becomes active. $BF41 write latches counts for coherent
32-bit reads; missed slots include idle time, not just rendering overruns.

## 5. Interrupts and timers

32-source PIC with latched pending bits, individual enable bits, global
gate, and CPU I flag. Lowest source number is highest priority. Events
latch even if masked; repeated events coalesce. A simultaneous set wins
over clear. Clear persistent device conditions before ACK or they may
immediately reassert. Pending/enable reset zero.

| Source | Current native RTL wiring |
|---|---|
| 0 | VBLANK (BASIC sprite service owns it) |
| 1 | Raster compare |
| 2 | Reserved; keyboard FIFO interrupt not wired |
| 3 | REU DMA completion, optional |
| 4 | GDC completion, optional (not simple blitter) |
| 5–6 | Reserved |
| 7 | Sprite collision, gated by $BF25 bit1 |
| 8 | Reserved |
| 9–12 | Timers 0–3 |
| 13–31 | Reserved/unwired |

NMI is separate: keyboard raw $1C generates RESTORE; firmware sets $BB84
only in BASIC bank 1 and consumes the request in safe polling paths.
This does not recover an arbitrary wedged application. $BFF6 legacy
video interrupt output is not wired as CPU NMI/IRQ on the native top.

IRQ installation: use K_IRQ_INSTALL while protecting pointer changes;
enable using K_IRQ_ENABLE_SOURCE (sets global gate). Execute CLI when
appropriate. The handler is called via fixed-ROM dispatcher, which
preserves caller A/X/Y and bank, acknowledges the selected source
before invoking its handler, services one per IRQ entry, distinguishes
BRK, and returns with RTI. The installed handler itself must return RTS.
Use fixed ROM or unbanked RAM, avoid reentrant KERNAL I/O, and keep
handler work bounded. Do not replace source 0 while relying on BASIC's
sprite service.

Timer n base $BF90+4*n: write reload low/high, then control bit0
enable / bit1 periodic. Writing control reloads the count; writing
offset 3 also reloads. Read offset 3 returns current high byte only.
Expiry after reload+1 **master clocks**, not selected CPU cycles.
One-shot clears enable; periodic reloads. ACK at PIC. Timer and video
events continue while CPU is stalled or CPU clock rate changes.

## 6. REU DMA and geometry

Default 256 KiB independent expansion RAM; $BFCC reports address bits,
up to a 24-bit REU address space in the DMA descriptor. DMA commands:
$80 CPU RAM→REU, $81 REU→CPU RAM, $82 fill REU,
$83 VRAM→REU, $84 REU→VRAM. Length zero represents 65,536 bytes.
Ranges validated before transfer; CPU RAM endpoint must not cross
$BF00, VRAM endpoint must not cross $40000, REU endpoint must fit capacity.
Protect live stack, code, firmware workspace and visible surfaces.
Main-RAM DMA stalls CPU through arbitration; fill and VRAM DMA can
run asynchronously. Writes to configuration while busy are ignored.
Poll status bit0; bit1 done, bit2 error (clear with W1C when idle).
There is no timeout/cancel API other than reset. RAM contents are
not promised initialized. A REU geometry operation also participates
in the busy/status ownership contract.

**Emulator availability:** All five DMA commands are implemented with
256 KiB separate REU memory ($BFCC=18). Registers hold the submitted
descriptor; reads do not expose the moving transfer cursor. The complete
range is checked before any data moves; invalid commands set error and
optionally latch PIC source 3, as do successful completions with done.
Write bit7 of $BFC1 to start; writes without bit7 do not launch.
While busy all REU writes (including W1C) are ignored.
Each byte takes two master clocks in the absence of contention.
CPU RAM DMA blocks further CPU instructions (including interrupt entry)
until completion, while timers, raster, SPI and other engines continue.
Fill and VRAM DMA do not stall the CPU. VRAM read/write phases yield to
CPU VRAM port accesses but take priority over the blitter/GDC; other
phases leave the port free. The CPU VRAM pointer and increment are
unaffected by DMA. Reset cancels an active transfer and retains REU
contents; newly constructed emulated REU memory is zero-initialized, not
a hardware initialization guarantee. Instructions and their MMIO writes
are modeled at instruction boundaries, with RAM-DMA stalls advanced in
bounded master-cycle chunks (up to 256). Exact bus-phase and simultaneous
raster/VRAM timing remain approximate. Geometry start ($BFCF bit7)
uses the same busy/status ownership but never requests CPU RAM or the
DMA VRAM port and does not assert DMA IRQ3.

Published BASIC TESTS/REU.BAS passes all ten assertions; KERNAL DMA
START/WAIT/STATUS/SIZE and VRAM round trip are also tested. The original
GRAPHICS/DMASHOW.BAS renders, saves and replays four 61,440-byte REU
images and restores the original palette and text mode on key exit.
The slideshow is not vblank-synchronized; do not assume tear-free output.

Geometry engine: set REU descriptor LM at $BFCD–CE; write $BFCF with
descriptor high bits 1:0, start bit7, mode bits6:2. Canonical modes from
RTL decode: $80 transform, $C0 projected vertices, $A0 polygon,
$B0 polygon+cull, $A8/$B8 with viewport clipping, $AC/$BC generate a GDC
list, $E4/$F4 scene lists (unsorted), $EC/$FC scene lists (sorted).
OR the descriptor high bits into the command. Some are implementation
modes, not independent stable KERNAL calls. The REU descriptor is 32 bytes for transform: source LMH (0–2),
destination LMH (3–5), count LM (6–7), column-major signed Q8.8
matrix (8–25), translation XYZ Q8.8 (26–31). Projection/polygon append
focal pixels, near depth Q8.8, signed integer screen center X/Y
(offsets 32,34,36,38; 40 bytes total). Projection returns 6-byte
signed integer XY/Q8.8 Z records. Polygon source contains 3–16 convex
XYZ vertices, destination count byte plus projected records (reserve
103 bytes, or 127 with viewport). GDC output/scene commands extend
to 44 bytes: byte40 color, bytes41–43 surface base. Scene source has
1–256 fixed 98-byte face records (count, color, packed vertices);
reserve 64*N+10 output bytes; sorted mode approximates painter ordering.
Scene byte43 bit7 enables lighting, bit6 selects 122-byte object-local
records with matrix/translation appended, bit5 auto-rasterizes,
bit4 auto-presents when bit5 is set (aligned page 0–2, not currently
active). See [geometry API](../GRAPHICS/geometry_api.md) for complete
descriptor layout, record formats, clipping and algorithm limits.
Do not confuse this with the CPU-side K_GEO descriptor below.
Serialize geometry, DMA, list reads and automatic raster/presentation;
keep descriptors, inputs and output allocations disjoint as required.
**Emulator availability:** all the above modes are implemented,
including signed checked matrix MAC (floor once before translation),
projection (truncate quotient toward zero, then checked signed center
addition), near and viewport clipping (truncated delta from the lower
coordinate endpoint), negative-winding culling and the 17–21-vertex
two-polygon list split. Bulk supports zero count and exact in-place
operation; invalid partial overlap fails before output. Single polygon
input is buffered and may overlap output. Scene source/output must be
disjoint. Sorted object-local records now use the correct 122-byte
stride in both passes of the shared RTL and emulator; unsorted and
98-byte scenes are unchanged. Stable far-to-near sorting uses the maximum
untranslated camera Z dot product; lighting follows the original world
normal L1 rule. The emulator computes integer results on the host, then
schedules output chunks with RTL-derived master-clock work estimates.
Bulk writes commit by vertex, polygon/list by record or face; partially
completed writes can differ on reset versus RTL. It is not cycle exact.
Geometry busy blocks other REU commands and ordinary list reads until
automatic rasterization; CPU instructions/timers and independent video
work continue. Automatic rendering waits for GDC idle and no pending
flip, reserves GDC command/status writes during rasterization, and
retains REU busy until raster completion or scheduled VBlank
presentation. GDC IRQ4 follows its normal enable; geometry completion
latches done/error only. An active target page is rejected at automatic
submission. Invalid generated surface can cause GDC error even after
list construction. No per-pixel depth buffer. No physical FPGA timing
claim.

Shared RTL fixture values, overflow/overlap/zero cases, clipped/cull/split,
scene sort/lighting/object record modes, manual/automatic render equality,
interrupt ownership, page-flip waits and reset are regression-tested.
Original GRAPHICS/CAMERA.PRG renders with no firmware changes and
passes pause/zoom/reset/Escape checks. Displayed scene frames are
distinct from host FPS; 99 actual page flips in 16M virtual cycles
(49.5 scene FPS with interval 2 at the emulator's 8 MHz master clock)
were observed. Linux SDL emulator CI and shared/FPGA RTL CI passed on
commit aa73021; this is simulation, not board qualification. Its original color 160 is black in the default palette;
the test counts indexed drawing pixels independently of RGB output.

## 7. Math accelerator

Integer/fixed-point unit, separate from BASIC's software floating point
and any future floating-point coprocessor. A and B are 16-bit operands;
result 32-bit. Write command to $BFBE, read status busy bit0/error bit1.
Do not write new operands while busy. Capability register $7F.

| Command | Result |
|---|---|
| 0 | Unsigned 16×16 product |
| 1 | Signed 16×16 product |
| 2 | Sine and cosine, signed Q8.8; angle 0–65535 = one turn, upper byte used |
| 3 | Unsigned (A << 8)/B |
| 4 | Signed (A << 8)/B |
| 5 | Unsigned 65536/B (Q8.8 reciprocal for Q8.8 input) |
| 6 | Unsigned 32/16 divide: numerator high word $BFB8–BFB9, low word A |
| 7 | Signed 32/16 divide with same operands |

A valid wide divide selects the remainder at $BFBA–BB immediately
(previous remainder until completion). Other commands, including invalid
commands and invalid wide divides, restore the sine view. Cosine is
retained. All writes while busy, including command writes, are ignored.
On reset operands/results/status are zero; capability stays $7F. An idle
command clears the previous error; undefined commands leave result
unchanged. Division errors clear the result and stored remainder.
Signed division truncates toward zero, remainder sign follows dividend.
Division by zero or signed wide INT32_MIN/-1 sets error. Divider is
iterative (32 master-clock steps); multiplication/trig latch results
on command. Signed Q8.8 multiply produces Q16.16; scale back by an
arithmetic shift. Trig quantization is 256 phase samples/revolution.
No interpolated trig or floating-point opcode extension is part of
this implementation. The native emulator implements all eight commands
using the same 65-entry quarter-wave ROM. It calculates division internally
but publishes the quotient/remainder only after 32 master clocks
(independent of CPU speed and DMA); CPU accesses are instruction-boundary
approximations. All 256 trig phases and arithmetic/error/timing cases,
original GRAPHICS/MATHHW.BAS (6/6), DIVHW.BAS (5/5) and ROM
K_MATH_EXEC/K_MATH_TRIG pass. The original native GEOTEST.PRG also
passes all eight CPU-side KERNAL geometry stages, MATHBEN.PRG executes
its multiply/divide/trig benchmark, and CUBELIVE.PRG animates a 3D cube
with Escape exit. REU geometry remains separate; no
cycle-exact comparison or physical FPGA validation is claimed.

## 8. Fixed ROM KERNAL ABI

Include [firmware/kernal.inc](../firmware/kernal.inc) in ca65 assembly.
Call with JSR unless explicitly noted. A/X/Y and flags are volatile
unless specified; disk/bank wrappers restore caller bank. These
services are non-reentrant; do not call from IRQ. Synchronous wrappers
may block. No undocumented internal ROM addresses are stable.

<!-- kernal-map:start -->
| Entry | Symbol | Contract |
|---|---|---|
| $F000 | K_RESERVED_F000 | Removed banked-RAM service; C set |
| $F003 | K_RESERVED_F003 | Removed banked-RAM service; C set |
| $F006 | K_SPRITE_ARM | Acknowledge/enable VBLANK sprite service, global IRQ and CLI; A/P volatile |
| $F009 | K_IRQ_INSTALL | A source, X/Y handler LM; C set if invalid, preserves caller I |
| $F00C | K_IRQ_ENABLE_SOURCE | A source; C set if invalid; enables global gate; preserves caller I |
| $F00F | K_IRQ_DISABLE_SOURCE | A source; C set if invalid; preserves caller I |
| $F012 | K_DMA_START | A op 0–4, X/Y descriptor LM; A status, C error/busy |
| $F015 | K_DMA_STATUS | A status, C hardware error |
| $F018 | K_DMA_WAIT | Wait idle; A status, C hardware error |
| $F01B | K_DMA_SIZE | A capacity exponent |
| $F01E | K_GDC_START | X/Y descriptor LM; starts line; A status, C error/busy |
| $F021 | K_GDC_WAIT | Wait idle; A status, C hardware error |
| $F024 | K_GDC_STATUS | A status, C hardware error |
| $F027 | K_GDC_SUBMIT | A opcode 0,1,2,3,6; X/Y descriptor LM; A status, C error/busy |
| $F02A | K_MATH_EXEC | A op 0–7, operands already set; wait, A status, C error/busy, X/Y preserved |
| $F02D | K_MATH_TRIG | A phase byte, returns A/X sine LM, cosine in $BFBC–BD |
| $F030 | K_GEO_ROTATE | X/Y descriptor LM; rotate XYZ in-place Y then X then Z |
| $F033 | K_GEO_PROJECT | X/Y descriptor LM; project to signed screen offsets, positive depth required |
| $F036 | K_GEO_MATRIX | X/Y descriptor LM; build rotation matrix |
| $F039 | K_GEO_TRANSFORM | X/Y descriptor LM; transform XYZ in place |
| $F03C | K_GEO_DOT | X/Y descriptor LM; dot result at offset 48 |
| $F03F | K_GEO_CROSS | X/Y descriptor LM; cross result at offsets 48–53 |
| $F042 | K_GEO_BULK | X/Y descriptor LM; transform packed vertices in place |
| $F045 | K_GEO_CLIP | X/Y descriptor LM; near-plane classify/intersect segment |
| $FFD0 | K_CLS | Clear text screen, home cursor |
| $FFD3 | K_COLOR | A foreground, X background; fill color maps |
| $FFD6 | K_LOCATE | A column 0–31, X row 0–29; no bounds check |
| $FFD9 | K_DEMO | Destructive: reset stack, copy banks 3–5 to RAM, jump $4000; reset to exit |
| $FFDC | K_BANKCALL | A ROM bank 0–14; JSR bank $C000; restore caller bank, return callee A/X/Y/P |
| $FFDF | K_BANKTEST | Bank diagnostic; preserve A/X/Y/P; result $BC70–71 |
| $FFE2 | K_CATALOG | Print directory; X/Y/P preserved; errors printed |
| $FFE5 | K_SAVE | K_NAME83, K_BUFFER, K_LENGTH; disk result, ZP $06–07 preserved |
| $FFE8 | K_LOAD | Same parameters, length = capacity; disk result, ZP $06–07 preserved |
| $FFEB | K_RDKEY | Blocking keyboard, A key, X/Y preserved; uppercase, ESC→3, backspace→$5F |
| $FFEE | K_COUT | A char; A/X/Y/P preserved; bit7 masked, CR newline, LF ignored, $5F backspace |
| $FFF1 | K_STOPCHECK | C set on BREAK; preserves A/X/Y, ordinary input stays queued |
| $FFF4 | K_DISKCMD | A operation and K_NAME83; disk result |
<!-- kernal-map:end -->

### Descriptor contracts

DMA descriptor (10 bytes): host address LMH, REU address LMH, length LM,
fill value, IRQ enable bit0. RAM high byte must be 0; VRAM high byte
0–3. Fill ignores host address but high byte 0–3. START preserves
ZP $06–07 and caller interrupt mask; A=1/C set if busy, A=$80/C set
if invalid operation/high byte. STATUS and WAIT return status bits0–2.

GDC descriptor (9 bytes): X1,Y1,X2,Y2,color,base LMH,IRQ enable.
For list submission: REU pointer LMH, budget LM, three reserved bytes,
IRQ enable. Start rejects busy A=1/C set, invalid opcode A=$80/C set;
preserves ZP $06–07 and caller interrupt mask. F01E is line only.

CPU-side K_GEO descriptor (distinct from REU geometry engine):
signed Q8.8 XYZ words offsets 0,2,4; Y/X/Z phase bytes 6,7,8;
unsigned focal length 9; projected signed offsets 10,12; scratch 14–23.
Rotate/project need at least 24 bytes. Extended descriptor: matrix
columns Q8.8 at 24–41; second vector 42–47; output 48–53; count at 54;
packed vertices at 55 onward, up to 33 (6 bytes each).
Matrix/transform/dot/cross use the relevant portions; allocate 55 bytes
for the common descriptor plus the bulk array. K_GEO_CLIP requires 54
bytes: near depth at 48, mask at 50, intersection XYZ 14–19 for
crossing endpoints, clobbers 20–23 and 52–53. Keep operands in range:
fixed-point arithmetic wraps on overflow; no saturation guarantee.
Math/geometry callers serialize the math unit. A/X/Y volatile unless
specified, C indicates error for geometry wrappers. See [KERNAL.md](../firmware/KERNAL.md)
for additional examples and historical validation details.

## 9. Disk and executable files

SDHC through SPI registers $BFFB–$BFFC. Raw FAT16 card, 512-byte sectors,
unpartitioned, one sector per cluster in the supplied image. Firmware
supports 8.3 names, single-component directory changes, no stream
OPEN/CLOSE/READ/WRITE or public raw-sector API. No format guarantee
for arbitrary PC-formatted SD cards. To use KERNAL file services:

| Parameter | Address |
|---|---|
| K_NAME83 | $BC20–$BC2A: uppercase, space-padded 8+3, no dot |
| K_BUFFER | $BC80–$BC81: pointer, advances during transfer |
| K_LENGTH | $BC82–$BC83: SAVE bytes / LOAD maximum capacity; remaining count on return |
| K_CWD | $BC90–$BC91: directory cluster, 0 root; firmware-owned |

SAVE creates only (no overwrite); LOAD rejects directories, zero-length
files and files beyond capacity/65,535 bytes. Raw transfers do not check
safe RAM ownership. On success C clear/A=0; on failure C set/A error,
$E1 generic FAT/operation or $E2 end/not found, other SD errors possible.
A failure may partially transfer or allocate space. K_DISKCMD A=0 DELETE
file, 1 MKDIR, 2 CHDIR, 3 RMDIR empty directory. CHDIR "." or ".." with
padding; root parent is root. CATALOG prints, not a machine-readable list.

MGK1 native executable format (12-byte header):
ASCII "MGK1", 16-bit load address, 16-bit entry address, 16-bit payload
length, 16-bit flags (currently zero), then payload. BASIC BLOAD and BRUN
take filename only; BSAVE filename,address,length writes entry=load.
Current implementation restricts native load/save to current free heap
gap (STREND through FRETOP, upper boundary exclusive). BLOAD does not
reserve this memory from future BASIC allocation. BRUN invokes entry
immediately; RTS returns through interpreter; preserve BASIC state.
Destructive full-RAM execution is a separate future implementation,
not permission to overwrite resident BASIC and return. The original
checked-in GRAPHICS/CAMERA.PRG passes BLOAD and BRUN execution
regressions in the emulator.

The native emulator and updated native Verilator SDL front end default
to the same persistent **4 MiB raw image `build/sdcard.img`**.
First launch seeds from the repository preload, later launches retain
the existing card. Only one writer at a time; close one front end
before opening the other. Exit cleanly to flush latest changes; keep
backups. Existing images do not automatically receive new preload
files. Headless/scripted/bounded tests use volatile media unless
`--sd-image PATH` is explicitly specified; `--volatile-sd` requests a
fresh copy. This is host backing, not a different guest filesystem API.
Both native RTL↔emulator and board-top SPI-backed isolated cross-engine handoffs passed differential CI; see the board-facing qualification below.

## 10. BASIC and native application development

See [BASIC.md](BASIC.md) for language syntax, tokenized program commands,
graphics, sprites, storage and examples. See the compatibility table
for remaining timing and qualification gaps. The normal boot reports
47,103 free bytes. To run graphics demos, first enter the GRAPHICS
directory (they are not stored in root):

```basic
CHDIR "GRAPHICS"
LOAD "GDC.BAS"
RUN
```

This original radial-line demo works in the functional emulator and
the RTL; press any key to return to text. The original
`CHDIR "GRAPHICS"`, `LOAD "DMASHOW.BAS"`, `RUN` slideshow also works
with REU DMA. It takes several virtual seconds to generate its four
images; it overwrites REU/bitmap storage but no SD files. The existing
`CHDIR "GRAPHICS"`, `LOAD "GDCLIST.BAS"`, `RUN` command-list demo also works.
The original CPU-side math-driven `CHDIR "GRAPHICS"`, `BRUN "CUBELIVE.PRG"`
demo works; Escape returns to BASIC. The original autonomous camera
demo, `CHDIR "GRAPHICS"`, `BRUN "CAMERA.PRG"`, also works.
Keys: +/- speed, 0 pause, W/S elevation, Z/X distance, R reset,
Q/Escape exit. To run the
existing general BASIC regression from root:

```basic
CHDIR "TESTS"
LOAD "ALL.BAS"
RUN
```

Minimal KERNAL example for ca65, targeting RAM (actual placement must
be chosen safely; no permanently free BASIC application region):

```asm
.setcpu "65C02"
.include "kernal.inc"
    jsr K_CLS
    lda #'H'
    jsr K_COUT
    lda #13
    jsr K_COUT
    rts
```

For assembly, use ca65/ld65 and a linker configuration appropriate for
the selected load address; the ROM linker layout is not an application
linker configuration. Preserve BASIC state on return and treat
undocumented ROM implementation labels as unstable.

## 11. Emulator build, test and run

From the existing repository checkout (Ubuntu, install once):

```sh
git fetch origin
git switch main
git pull --ff-only
sudo apt install build-essential pkg-config libsdl2-dev python3
```

Build, regression, and interactive run from the repository root:

```sh
make -C emulator -j"$(nproc)"
bash emulator/test.sh
./build/emulator/mgk1-emu
```

The normal binary opens an SDL window, no OpenGL/EGL necessary. For
SSH/XQuartz, use a functioning X11-forwarded login and, if necessary,
`SDL_VIDEODRIVER=x11 ./build/emulator/mgk1-emu`. Reconnect SSH when
the forwarded display becomes stale. Ctrl+backslash in the window is
RESTORE, Ctrl+C in the window is BREAK. Close window to exit.

A host-only SDL status bar below the guest image reports selected CPU MHz
($BFED), percent of real-time master-clock pacing, effective MHz estimate
(selected MHz × real-time ratio), and actual guest frames presented per
wall-clock second. It refreshes every 0.5 seconds and reports over 100%
when uncapped. FPS excludes status-only and expose redraws and may be lower
than virtual VBLANK frequency. The SDL frontend catches up master-clock
execution after blocked host presentation, skipping outdated visual frames
rather than slowing the guest; actual X11 performance depends on the host
and link. SDL exit statistics count skipped guest frames.
This is not an instruction-throughput or
DMA-stall counter. It does not change the guest raster or VRAM; PPM
captures and headless execution remain guest-only.

```sh
# No SDL development libraries:
HEADLESS_ONLY=1 bash emulator/test.sh
# Standalone benchmark, volatile card:
./build/emulator/mgk1-emu-headless --cycles 65000000 --script emulator/disk-workload.txt
# Run GUI unthrottled:
./build/emulator/mgk1-emu --uncapped
# Explicit fresh card:
./build/emulator/mgk1-emu --volatile-sd
```

Results always go to **`build/results.txt`**, preserving the existing
SCP retrieval command. Final test images:
`build/emulator/screen.ppm` (text), `build/emulator/bitmap.ppm` (GDC demo),
`build/emulator/sprites.ppm` (SPACE.BAS), `build/emulator/dma.ppm` (DMASHOW.BAS),
`build/emulator/list.ppm` (GDCLIST.BAS). Tests are isolated from the persistent
interactive card. See [emulator/README.md](../emulator/README.md) for
details and [native/README.md](../native/README.md) for the RTL simulator.
The emulator consumes committed prebuilt ROM and SD initialization
files; no Verilator or firmware toolchain is required to build it.
Rebuilding firmware is a separate procedure in the root README.

### Cross-engine guest regression

With CMake and Verilator installed (on macOS: `brew install cmake verilator`),
run from the repository root:

```sh
bash native/differential-test.sh
```

This headless test executes the original SD-resident BASIC regressions and
GRAPHICS demos on both engines; compares indexed VRAM, REU command data,
GDC completion status and isolated FAT image bytes, and reopens each
engine's saved card in the other. CAMERA is paused at its initial pose
before comparing the first two presented pages. It does not assert exact
cycle timing, host FPS, or physical FPGA acceptance. The test uses temporary
cards, never the interactive shared image, and writes `build/results.txt`.
The first complete cross-engine CI run passed ([run 53049245842](https://github.com/mgkaiser/6502/actions/runs/53049245842)) on integration candidate ff5965f: all 43 original BASIC checks, three 61,440-byte indexed frames, both 44-byte generated CAMERA lists, 25-byte GDCLIST input, completion status and both 4 MiB SD images matched. Each engine reopened the card saved by the other. This is guest-visible functional evidence, not a cycle-exact or physical hardware qualification.

### Board-facing full-firmware simulation

```sh
bash native/fpga-test.sh --boot-only
bash native/fpga-test.sh
```

The separate Verilator target wraps the unmodified `top_fpga` with the
existing SDHC model connected through its external SPI pins. The board
default PIXEL_DIV=4 is retained; the renderer clock is four times the
system clock, phase-related as in the FPGA RTL testbenches. The board
system clock is nominally 19,429,920 Hz; pacing/timeout budgets are normalized
to 8 MHz reference cycles, while sprite and page-flip tests wait on guest
milestones. This does not change either target's actual guest timing.

Both differential binaries share a C++ guest workload implementation;
the native↔emulator and FPGA↔emulator comparisons are independent CI gates.
The board test mounts temporary 4 MiB images during reset, types through
the logical keyboard handshake, reads the actual card/pixel/device outputs,
and never injects program bytes or bypasses production firmware.
The updated shared workload checks arithmetic, CATALOG, directory
creation, save/load/run, opposite-engine reopen, deletion and directory
cleanup, comparing backing images before writes, after save and after
cleanup. Board pin activity is counted and required on disk workflows.
The full workload also compares the five BASIC suites, GDCLIST indexed
frame and actual RGB raster, CAMERA paused pages and REU lists, SPACE
sprite endpoints and rendered pixels, and all four DMASHOW transfer pages
with key exit/palette restoration. Tests use bounded waits and the same
stable log path.

**Qualification status — passed (2027-01-01):**

On 2027-01-01, the user-provided native macOS log for `e954723`
(Verilator 5.054) passed both the board boot-only gate and the complete
board-facing differential suite. All 43 BASIC assertions passed on both
engines. Both 61,440-byte CAMERA pages and both 44-byte REU command
lists, all four 61,440-byte DMASHOW pages, the 61,440-byte GDCLIST
indexed framebuffer, 184,320-byte actual GDCLIST RGB raster, 25-byte
GDCLIST input and completion status matched. SPACE movement, animation,
four displayed endpoint pixels, glyph bytes and key exit passed.
Initial, saved and post-cleanup 4 MiB SD images matched byte-for-byte in
both the boot-only and full tests, including opposite-engine reopen,
LOAD/RUN, DELETE, RMDIR and CATALOG. During the full board workload the
external SPI pins carried 1,567,736 selected rising edges; opposite-engine
reopen used another 181,997 selected rising edges.
The [Linux differential CI](https://github.com/mgkaiser/6502/actions/runs/53171845690) also passed both the
native-reference and board-facing firmware jobs on that same commit;
the emulator, shared/FPGA RTL (including macOS), and BASIC firmware
workflows all passed.

These results qualify the tested firmware and guest workloads across
the three simulated execution targets. They do not establish cycle-exact
timing, all future peripheral behavior, synthesis, BRAM inference, or
physical FPGA/SD/USB/HDMI operation. Re-run the acceptance gates on the
community preview release candidate.

## 12. Compatibility and maintenance

| Feature | Functional emulator | Native RTL reference |
|---|---|---|
| CPU, memory and ROM banks; BASIC boot | Implemented; opcode/differential qualification incomplete | Implemented |
| Text, tile/bitmap backgrounds, palette, split, scrolling | Implemented | Implemented |
| Keyboard/RESTORE, timers, PIC, CPU-speed register | Implemented, approximate timing | Implemented |
| Blitter | Implemented, instruction-boundary timing | Implemented |
| Page flip / presentation counters | Implemented; parity qualification pending | Implemented |
| SDHC SPI and FAT16 | Implemented; BASIC regression 17/17 and persistent reopen passed | Implemented; cross-engine persistent image and reload passed |
| Sprites and collision | Implemented (64 slots, level IRQ, SPACE.BAS tested); sub-scanline timing approximate | Implemented |
| REU + VRAM DMA | Implemented, 5 commands; BASIC 10/10, KERNAL and four-page slideshow tested; arbitration approximate | Implemented |
| GDC direct line/rectangle/fill/clear | Implemented; register, timing smoke and real BASIC radial demo passed | Implemented |
| GDC REU lists/polygons | Implemented; LIST.BAS 5/5, KERNAL and rectangle/triangle demo tested | Implemented |
| GDC affine list $07 | Implemented; 35 oracle vectors and typed demo pass locally | Both actual video/REU backends passed 35 oracle vectors on user macOS e6c95ca; updated demo guest differential pending |
| GDC textured triangle $08 | 12 oracle vectors pass locally | Both actual RTL video/REU backends passed 12 oracle vectors in Linux/macOS CI at e3c0e04; physical qualification pending |
| Affine scanout mode 3 | Functional frame, split, commit and address-mode tests pass locally | Linux/macOS CI at e3c0e04 passed full-line RGB comparison of actual board and native RTL, including sprite priority; physical timing/fit pending |
| Math accelerator (integer, Q8.8, trig) | Implemented; all 8 commands, 256 trig phases, original BASIC hardware tests 6/6 and 5/5, KERNAL wrappers | Implemented |
| REU geometry (including automatic scene submit/present) | Implemented; bulk, polygon, scene, object, lighting, sorted and auto modes; CAMERA.PRG tested; timing approximate | Implemented; sorted-object stride corrected, RTL CI aa73021 passed; physical board qualification pending |
| 65CE02 extensions / future floating-point coprocessor / MGK# | Design work, not part of this ABI | Not implemented on this branch |

User-confirmed XQuartz output works in text/tile modes 1 and 2.
Direct mode 0 GDC rendering is headless-tested; real window GDC acceptance
and physical FPGA qualification remain pending. The independent emulator uses instruction-boundary
device deadlines rather than cycle-exact timing. Do not conclude
unimplemented hardware is working from BASIC startup alone.

**Board-facing FPGA RTL:** `6502_fpga.v` now routes the same public
video, keyboard and PIC addresses to the board-facing peripherals. The
FPGA backend implements programmable bases/maps, 11-bit scroll, split,
1/2bpp tiles, bitmap wrapping, all 64 sprite descriptors, flip/expansion,
behind-foreground priority, collision flags/IRQ, and asynchronous
rectangular copy/fill. No guest register/descriptor allocation changed.

FPGA backgrounds and sprite descriptors are sampled by the synchronous
renderer one line ahead; a 64-bit collision mailbox transfers completed
line results into the system-clock sticky flags. The exact cycle at which
a collision becomes visible may differ from the native raster-group
implementation. A clear can be followed by a still-in-flight collision.
The FPGA blitter uses one available port clock per fill byte and three
(copy read, capture, write) per copy byte; CPU and REU retain priority
over port accesses, GDC waits for blitter completion. The renderer has
its own synchronous read port. Software should poll busy rather than
assume an exact transfer duration. Actual BRAM inference, clocks,
mailbox CDC constraints and timing closure are not yet qualified.

The FPGA top exposes a logical `keycode[7:0]` input and `keystrobe`
output synchronous to `clk`: hold bit7 high with the low seven bits
equal to the requested code until the acceptance strobe, then return
bit7 low for at least one clock. This is the same 16-byte FIFO and
RESTORE ($1C) contract as native RTL; the existing external active-low
RESTORE pin is also retained. The physical MCU/USB input adapter and
any asynchronous input conditioning are separate board work.

Physical SD uses SPI pins, not a host card model. Board-facing clocking
uses PIXEL_DIV=4, unlike the native 8 MHz reference. Run
`bash native/rtl-test.sh` for shared RTL, actual CPU board-top MMIO/keyboard
tests, FPGA/REU/GDC list integration, and comparative FPGA display
scanlines including the full 64-sprite overlap case. RTL CI passed on 57f3f13 ([run 53077162976](https://github.com/mgkaiser/6502/actions/runs/53077162976)): actual CPU MMIO/FIFO/NMI, GDC/REU integration, fill/copy arbitration, five exact 256-pixel scanlines and the full 64-sprite collision bitmap. The full-firmware differential target passed on the board-facing top in
Linux CI and the user's native macOS Verilator run on e954723 (see above).
The tested original firmware boots with real modeled SPI pin traffic,
keyboard, graphics, sprites, DMA and persistent media. Synthesis, BRAM
inference, physical SD/USB/HDMI and board timing remain separate
acceptance milestones.

**Host toolchain portability:** a macOS Icarus Verilog 13.0 run stopped at
REU elaboration because internal signals were referenced before declaration.
The RTL declaration order is made explicit in the REU, math, native/FPGA
video controllers and both tops, with a matching geometry testbench fix.
No register definition, expression, sequential operation, timing, or guest ABI
is intentionally changed. The macOS RTL CI job runs the same regression script;
physical qualification remains separate.

Maintenance rule: **every change that affects guest-visible addresses,
bit meanings, ABI, memory ownership, file formats, timing or emulator
parity must update this reference in the same commit.** Add new
registers/entries without renumbering stable ones. Keep the public
ca65 include, examples, RTL and emulator regression tests in agreement.
The repository reference checker validates full CPU/I/O/zero-page coverage,
fixed-ROM entry addresses against kernal.inc and the committed ROM,
BASIC zero-page binary anchors,
and audited source fingerprints. A changed fingerprint is a review
request, not proof of an ABI break; audit, revise the text where needed,
then explicitly refresh the fingerprints with
`python3 scripts/check_programmers_reference.py --refresh-fingerprints`.
Run `python3 scripts/check_programmers_reference.py` to check without
refreshing. This cannot prove every
semantic assertion; regression and code review remain essential.

Primary implementation sources: [top-level decode](../6502_simulator.v),
[FPGA top](../6502_fpga.v), [FPGA video](../video_chip_fpga.v), [FPGA VRAM](../vram_fpga.v),
[ROM](../rom.v), [video](../video_chip.v), [VRAM](../vram.v), [GDC](../gdc.v),
[REU](../reu.v), [math](../math_accel.v), [PIC](../irq_controller.v),
[timers](../timers.v), [console](../firmware/console.s), [BASIC extensions](../firmware/basic/extensions.s),
[SD driver](../firmware/sd.s), [ROM builder](../build_basic.py),
[emulator machine](../emulator/machine.cpp). Historical supplements:
[REU](../firmware/REU.md), [interrupts](../firmware/INTERRUPTS.md),
[KERNAL](../firmware/KERNAL.md), [roadmap](ROADMAP.md).

<!-- audited-sources:start -->
Audited implementation files (Git blob SHA-1; maintained by the checker):

| Source | Audited blob |
|---|---|
| `6502_fpga.v` | `8cf39ca8ee1e634f095ecb4851099c85946011a0` |
| `6502_simulator.v` | `b2bff4194ff8064f56cb1dde5899663aa401eaf8` |
| `ALU.v` | `8d05fc03b0f982a556e5fb8ef9b22d0b8de1ee5a` |
| `affine_blitter.v` | `27ea902325e2dd2bf1cf8d6671666247e1d1a4c8` |
| `affine_scanout.v` | `067c766433fe1ec73395fac53be1ef2208d66e98` |
| `build_basic.py` | `a4ef2a5220037cede2bf7ac65f48b8cdd422e4ed` |
| `build_rom.py` | `f14e61768723d78afa3022820f412704e5175251` |
| `bus_arbiter.v` | `95ce79aea75df6568fbf2651272fa398b2286a9b` |
| `common/sd_image.hpp` | `cfbcce29cd32715ed22c7d05e852e342c727ece4` |
| `cpu_65c02.v` | `8bc48e1124c70cf4f24ee37d259f04aaa2a8c91e` |
| `cpu_speed.v` | `7a059631986e8900556ee960b7afe311eb62e29e` |
| `emulator/cpu.cpp` | `8547977bb91d751c93f5e1b0ed72e77fe8d8543b` |
| `emulator/cpu.hpp` | `b33c14a79da4e1b7598ab8c5f746b9e92458b760` |
| `emulator/geometry.cpp` | `8efd43888f548e8efe48b1863d0a303bf9372a68` |
| `emulator/machine.cpp` | `26a5e73b4248d61208fb90dae7598baa3bbf20a6` |
| `emulator/machine.hpp` | `31ae697dca0256468a7f1100534b1f061f3ef19a` |
| `emulator/main.cpp` | `be1f7011a5811c6c3e83f7a873b86cffbd87282d` |
| `emulator/sd.cpp` | `180a01022d69bc861cac5ab54301f12f1da0fd3a` |
| `emulator/sd.hpp` | `77581d397dc538d8d21827075def3c28e5a7c1e1` |
| `emulator/sdl.cpp` | `dba878c847283314d217190ccbef3a6934872c3b` |
| `emulator/status.hpp` | `856490d6ea4b184b4e8e58c49c1eeaea5069583f` |
| `firmware/bankcall.s` | `c21e1cf94fb5c69cba547cdd0613c264d3add7bf` |
| `firmware/basic/extensions.s` | `1240fa1d750864bc690c96734c347c2b959a27d9` |
| `firmware/console.cfg` | `e2f27fe329afe50bb784c230bf56a160f2d91e51` |
| `firmware/console.s` | `40a6df8e60a81443e5e3b7c5488c17b2893c9349` |
| `firmware/geometry.inc` | `30999e5627ba6f2fa14ca0990e7e39d3a272bb09` |
| `firmware/kernal.inc` | `325ab8e6e652c304516e7b5d293b37ef51f95a7d` |
| `firmware/sd.s` | `f6181eff3cb9410c391d85d71e262e6178c6f68c` |
| `gdc.v` | `007d5f9194c63f1d17f0217ca784b0a6362f7fb8` |
| `geometry_accel.v` | `9794999abe3a84e2c3bbcfba8c1be3fa12faa639` |
| `geometry_bulk.v` | `768f6d98e531aad94a97b44bc0deab57a5374c7d` |
| `geometry_clip.v` | `d4df6dbea2999c847ff9875eb188ddcadb7e9f8d` |
| `geometry_polygon.v` | `5be410db27a8cf5d5bc7dd5dfe1a7e79c47809c1` |
| `geometry_project.v` | `b173bb89367b62a2e6eb6273bfbfe2ab0d294297` |
| `hvsync_generator.v` | `40c04e7a76b4d6f3e9af0d235475c16ba47bf4d2` |
| `irq_controller.v` | `f3ae93fb8d7e668efdab1ab97747452d920302c3` |
| `keyboard.v` | `daa750a2c96049421881936e85e1d3761bbca2ff` |
| `math_accel.v` | `75676d7f2664a3fe86f5def99255f24e7e5c21de` |
| `native/main.cpp` | `1b3225aa78b5d4bc8aa81289d41c5060f70c7fe3` |
| `native/sd_backing.hpp` | `7b4caa0f572177ddc49d1fa34b3c77ecd135f83b` |
| `native/sdl.cpp` | `fcb834fec49d1d5145015da412b57c7d2737b509` |
| `ram.v` | `300bfd5ed89907635e4ad978e47d58ebad819332` |
| `reu.v` | `b8618310685b7bf126645d2eb3dc5a31ca585f4e` |
| `rom.v` | `583303c1bc0cd6fd3b86d69fe057bb45be73dfe2` |
| `sd_card_sim.v` | `7968895f12f391c7320267416ab188514fa1f72f` |
| `spi_controller.v` | `9326992c93c255fc41ca59ec18790351d86cc1ef` |
| `timers.v` | `297c8f561637561c7a495b937b89d75ae8d15be6` |
| `video_chip.v` | `75c63d5f359e395146d664d10248f5233f06beee` |
| `video_chip_fpga.v` | `d592b9fa42f944e475a6fd40dbef85a00ce1df92` |
| `viewport_clip.v` | `155711abea032368003c85d22f6fde4e874d45b8` |
| `viewport_edge.v` | `c5c2eb9e78e966f9f72479533bf28a1e224e9949` |
| `vram.v` | `c84e46643de791f6fb6f08ee942bc69dd49ca7fa` |
| `vram_fpga.v` | `61546441f6803279718a7e8312cbddd44cd6e6bb` |
<!-- audited-sources:end -->
