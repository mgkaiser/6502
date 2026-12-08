# MGK-1 — MGK KERNAL API (ABI v1)

The fixed ROM jump table is the public assembly-language interface. Include
`firmware/kernal.inc` in ca65 programs. Existing entry addresses and parameter
meanings are reserved for compatibility; new services must not renumber them.
This is the current implementation, not a claim of Commodore binary compatibility.

## Calling conventions

Call with JSR unless noted. A, X, Y and flags are volatile unless explicitly
preserved below. Disk services restore the caller's ROM bank. Services are
synchronous and non-reentrant; do not call from an interrupt handler. Initialize
the console through normal firmware boot before using it. Use writable ordinary
RAM for file buffers, avoiding stack, firmware workspace, I/O and active code.
The banked window is switched to bank 2 during file transfers.

| Entry | Inputs | Outputs / preservation |
|---|---|---|
| FFD0 CLS | none | clears text map, homes cursor |
| FFD3 COLOR | A foreground, X background | fills text color maps |
| FFD6 LOCATE | A column 0–31, X row 0–29 | sets cursor; no bounds check |
| FFD9 DEMO | none | resets stack, copies banks 3–5 to $4000–$9FFF and jumps to $4000; destructive, reset to exit |
| FFDC BANKCALL | A bank 0–14 | calls $C000 in selected bank, restores caller bank; callee A/X/Y/P returned; X is not an entry selector |
| FFDF BANKTEST | none | preserves A/X/Y/P; diagnostic results at $BC70–71 |
| FFE2 CATALOG | none | prints current directory; preserves X/Y/P, not A; errors printed, no machine-readable status |
| FFE5 SAVE | filename, buffer, length | disk result; preserves ZP $06–07 |
| FFE8 LOAD | filename, buffer, capacity | disk result; preserves ZP $06–07 |
| FFEB RDKEY | none | blocks, returns key in A; preserves X/Y; lowercase converted to uppercase, ESC to 3, backspace to $5F |
| FFEE COUT | A character | preserves A/X/Y/P; masks bit 7, CR advances row, LF ignored, $5F backspaces |
| FFF1 STOPCHECK | none | preserves A/X/Y; C set for Ctrl-C/ESC; checks FIFO head for BREAK; ordinary keys are intended to remain queued |
| FFF4 DISKCMD | A operation, filename | disk result; operations below |

## Disk parameter block

All multi-byte values are little-endian.

| Address | Meaning |
|---|---|
| $BC20–$BC2A | 11-byte uppercase space-padded name: 8 base + 3 extension, no dot separator |
| $BC80–$BC81 | buffer pointer, advanced by bytes transferred |
| $BC82–$BC83 | SAVE byte count or LOAD maximum capacity; remaining count on return (zero on success) |
| $BC90–$BC91 | current directory cluster, zero for root; firmware-owned, reset on boot |

SAVE creates a new file, never overwrites. LOAD rejects directories, zero-length
files and files exceeding capacity or 65535 bytes. Neither service checks that
the supplied buffer is safe. SAVE/LOAD transfer raw bytes, not necessarily BASIC.
On failure a partial transfer or allocated orphan cluster is possible; no
transactional guarantees. BASIC uses these same services for tokenized programs.

DISKCMD A=0 DELETE file; 1 MKDIR; 2 CHDIR; 3 RMDIR empty directory.
For CHDIR, use padded "." or ".." names for current/parent; root parent is root.
Single path component only. RMDIR rejects nonempty directories. DELETE rejects
directories. CATALOG, SAVE and LOAD use current directory. FORMAT is not provided.

SAVE, LOAD and DISKCMD return carry clear/A=0 on success, carry set/A error on
failure. $E1 is generic invalid FAT/operation; $E2 is directory end/not found.
Other values can be SD response/token errors. Error codes are not yet exhaustive.
Known issue: BASIC RMDIR rejection may be silent even though contents are protected.

## Example (ca65)

```asm
.include "kernal.inc"
    jsr K_CLS
    lda #'H'
    jsr K_COUT
    lda #13
    jsr K_COUT
    jsr K_RDKEY

    ldx #10
copyname:
    lda filename,x
    sta K_NAME83,x
    dex
    bpl copyname
    lda #<$1000
    sta K_BUFFER
    lda #>$1000
    sta K_BUFFER+1
    lda #<$0200
    sta K_LENGTH
    lda #>$0200
    sta K_LENGTH+1
    jsr K_SAVE
    bcs failed
    rts
failed:
    rts
filename: .byte "TEST    BIN"
```

## Reserved memory and future work

$0200–$020C contains console/bank scratch; $BC00–$BCFF is storage workspace;
$BD00–$BEFF is sector buffer; $BF00–$BFFF is I/O. BASIC additionally owns its
zero page and program/variable memory. Do not overwrite active BASIC state when
calling from USR. The SD bank's $C000 jump table is internal, not a bank-independent
public ABI. FAT16 currently supports unpartitioned 512-byte sectors, one sector
per cluster, up to 65535 sectors. The browser card is volatile simulated RAM.

Planned but not implemented: OPEN/CLOSE/READ/WRITE streams, public nonblocking key input (BASIC GET$ exists),
public raw-sector wrappers, richer error codes, saved-program compatibility guarantees
and saved-program format versioning. The double-newline wrap issue remains open:
BASIC and console track columns separately; deferred console wrap alone did not
resolve all cases. Do not infer that these planned features are available.

## IRQ and sprite service

$F006 SPRITE_ARM: acknowledges source 0, enables it and global IRQ, executes CLI and returns. Clobbers A/flags. The eight 16-byte sprite records at $BB00–$BB7F and scratch $BB80–$BB83 are firmware-owned. The VBLANK handler preserves VRAM address and increment; it updates positions and animation glyph pointers. Use BASIC commands or implement your own synchronized descriptor updates; no public assembly scheduling API yet.

IRQ registers: $BF80–83 pending, $BF84–87 enable, $BF88–8B W1C ACK, $BF8C priority vector, $BF8D global gate. Handler table $BBC0–$BBFF contains 32 little-endian addresses. Install pointers with IRQ masked, preserve previous processor status, and enable the relevant source. Source 0 belongs to the sprite service. The dispatcher preserves A/X/Y and bank, acknowledges the selected source before calling its handler, and handles one source per entry. Handler returns RTS, not RTI; use fixed ROM or unbanked RAM, avoid non-reentrant KERNAL services. BRK is distinguished and returns without dispatch. Default handler is RTS. NMI currently reserved/disconnected. See [interrupt reference](INTERRUPTS.md).

## Removed banked RAM ABI

$F000 and $F003 are reserved compatibility stubs returning carry set. CPU-mapped banked RAM no longer exists. $BFFD selects ROM only; do not switch it while executing in the banked window. REU DMA is implemented; see public DMA API below.

## Memory ownership

$0000–$BEFF is RAM, $BF00–$BFFF I/O, $C000–$DFFF banked ROM, $E000–$FFFF fixed ROM. BASIC startup sets its upper memory boundary to $BB00; its program begins at $0301. $0200–$021F is console/graphics scratch, $BB00–$BB83 sprite state, $BBC0–$BBFF IRQ table, $BC00–$BEFF disk workspace and sector buffer. Do not treat unused-looking firmware bytes as application scratch.

IRQ API: $F009 install (A source, X/Y pointer), $F00C enable, $F00F disable (A source); carry indicates invalid source, preserves caller I flag. See INTERRUPTS.md for timers and deferred RESTORE.

## Public KERNAL DMA API
Fixed entries $F012 START (A=0 RAM→REU, 1 REU→RAM, 2 fill, 3 VRAM→REU, 4 REU→VRAM; X/Y=descriptor pointer low/high), $F015 STATUS, $F018 WAIT, $F01B SIZE (A=capacity exponent, bytes=2^A). Descriptor in readable ordinary RAM: host address LMH (high zero for RAM, 0–3 for VRAM), REU address LMH, length LM (zero=65536), fill byte, IRQ enable bit0. Fill ignores host address but descriptor high must be 0–3. START returns A=status bits 0–2, carry set on hardware error, A=1/C set if already busy, A=$80/C set for invalid operation/high byte. STATUS/WAIT return A=status and C set on hardware error; WAIT spins until idle. START preserves caller interrupt mask and zero page $06–07; A/X/Y and other flags volatile. RAM transfers stall CPU, fill/VRAM asynchronous. No reentrancy: serialize DMA ownership across BASIC, application and IRQ handlers; do not call from IRQ. Caller must protect active code, stack and firmware workspace. IRQ source 3 optional. No timeout or cancellation. BASIC continues using existing register interface. DEMO adds KA–KF (53 total) covering fill, RAM readback, roundtrip, invalid operation, status/capacity, invalid RAM range. VRAM API-specific and busy-rejection tests still pending. SD-to-REU remains parked. CI/browser validation pending.

2026-12-02: Build 152 user-confirmed 53/53. Added KG–KJ for public KERNAL VRAM DMA crossing 64K boundaries, full readback, busy rejection preserving configuration, and original fill endpoint verification. Expected DEMO 57/57; validation pending. No clock or hardware changes. SD-to-REU parked; physical FPGA validation outstanding.

2026-12-02: GDC line integrated into both tops (FPGA legacy video still lacks other extended registers). BF3F IRQ enable bit0 latched on START, completion pulse PIC source4. KERNAL F01E START X/Y pointer to nine bytes X1,Y1,X2,Y2,color,base LMH,IRQ enable; F021 WAIT, F024 STATUS return A bits0–2 and carry on error; START rejects busy A=1/C set, preserves interrupt mask and ZP06/07. BASIC LINE now synchronous hardware on $10000, existing coordinate validation retained. TESTS/GDC.BAS expects PASS9 FAIL0; GRAPHICS/GDC.BAS visual radial lines, key returns text. Standalone RTL checks stall, busy rejection, latched color, clipping, IRQ and invalid surface; existing video tests cover actual VRAM. CI/browser/physical acceptance pending; no polygon/rectangle commands yet. SD-to-REU parked.

2026-12-02: GDC incremental extension: BF36 START bit0 plus opcode bits5:3 (0 line,1 outline rectangle,2 filled rectangle,3 REU list). List pointer BF37–39, byte budget BF3A–3B (nonzero); records opcode 0–2 plus eight existing coordinate/color/base bytes, FF terminator. REU fetch stalls while DMA busy; out-of-capacity and exhausted budget error. Caller must not modify list during execution. Both tops wired. Existing tests adapted; new rectangle/list tests, polygon engine and CPU-level API diagnostics still pending. CI/browser acceptance pending. Physical REU read-port synthesis not validated.

2026-12-02: Added REU list polygon opcodes 4 outline,5 filled. Eight-byte header uses vertex count (3–16), three reserved bytes, color, base LMH, followed by count XY byte pairs. Unsigned per-pixel edge crossing parity supports concave polygons; boundary inclusion uses exact integer collinearity (not Bresenham outline). This is a brute-force prototype, not optimized scanline filling; full-screen scan per polygon. Added list RTL test and GRAPHICS/GDCLIST.BAS (destructive BC00 workspace/REU0). CI/browser validation pending; dedicated KERNAL diagnostics and efficient polygon rasterization remain outstanding.

2026-12-02: Polygon rasterizer revision: closed Bresenham edges for both polygon types; filled polygons compute one intersection per active edge per scanline, toggle a 256-bit crossing mask, then sweep parity across the row. Concave even-odd fill, clipped to visible rows, boundary drawn separately. Unsigned division/modulo currently combinational; FPGA timing/resource and browser compatibility pending. Existing command ABI retained. Dedicated KERNAL API extension and diagnostics still pending.

2026-12-02: KERNAL F027 GDC_SUBMIT A=0 line,1 rectangle,2 filled rectangle,3 REU list; XY points to existing nine-byte descriptor (list: pointer LMH, budget LM, three reserved bytes, IRQ enable). F01E remains line-only. Invalid opcode A=$80/C set, busy A=1/C set. Added DEMO GA rectangle/IRQ pending/readback and GB invalid opcode (59 expected total). CI and browser validation pending.

Framebuffer management (implementation, validation pending): GDC opcode 6 CLEAR uses existing descriptor color/base, ignores coordinates, writes 61440 bytes asynchronously. F027 accepts A=6 (4/5 list-only). $BFFF write $80|page (0–2) queues aligned bitmap page at vblank; read bit7 pending, bit6 done, bit5 override, bits1:0 active page. Write $40 when idle restores legacy base immediately. Requests while pending ignored. Wait for GDC completion before requesting flip. $BFFE remains reserved for border. FPGA physical validation pending.

Math accelerator BFB0–BFBF: operands A/B little endian offsets 0–3, product little endian 4–7, angle 8–9 (65536 units/turn, upper 8 bits used), signed Q8.8 sine/cosine offsets 10–13. Write offset14 command 0 unsigned multiply, 1 signed multiply, 2 trig; results latched on write clock. Read offset14 zero (no busy), offset15 capability 7. Q8.8 multiplication returns full Q16.16 product; caller shifts as needed. Both tops wired. Memory-mapped assembly interface; dedicated KERNAL wrappers and regression validation pending.

Benchmark cycle counter $BFE8–$BFEB: write zero to reset running 32-bit system-clock counter; write nonzero to latch snapshot; read four little-endian snapshot bytes. Wraps at 2^32 cycles. BENCH.BAS reports cycles and equivalent milliseconds at nominal 19.42992 MHz, including BASIC loop/register overhead, not host wall time. Both tops implemented; validation pending.



Integrated iterative divider commands 3/4/5, geometry.inc Q8.8 math helpers, DIVHW.BAS regression. SD builder now chains directory clusters. Full 3D geometry and stage profiling still pending.


Temporary native/replay benchmarks retired; MODE accepts only 0–2, bank 6 reserved again. BFEC pixel divider and BFE8–EB cycle counter retained. Geometry library adds checked signed Q8.8 projection component and translation; full transforms, clipping, culling and sorting pending.

GRAPHICS/CUBE.BAS: reference solid cube demo using BASIC floating-point Y/X rotations, camera translation, perspective projection, projected winding culling, descending face depth sort, REU GDC filled polygons and double buffering. Camera depth fixed at 5 with unit cube so near plane never crossed; clipping and native 3-axis library still outstanding. Demo uses A000 scratch and REU offset zero. Runtime validation pending.

CPU speed control: $BFED read/write literal 1,2,4,8 MHz; reset 8; other writes ignored. Fractional RDY cycle enables at nominal system rate 4857480*PIXEL_DIV; browser divider now 2 (9.71496 MHz system), FPGA remains 4 (19.42992 MHz). CPU bus strobes gated with same enable; DMA, video, timers, SPI and cycle counter remain system-clocked. Rates are average cycle throughput before DMA stalls, not uniform physical clock periods. Physical timing closure and browser validation pending. GRAPHICS/CPUSPD.BAS checks readback and invalid writes; RTL cpu_speed_tb checks enable counts.

KERNAL boot explicitly writes 8 to $BFED before peripheral initialization, restoring 8 MHz even when entered without a hardware reset. Ordinary BASIC warm entry does not change the selected speed. Firmware build and boot validation pending.


Native executable format revision: BASIC upper boundary restored to $BB00 (no permanent reservation). MGK1 header: magic, load address, entry address, payload length, flags (all four fields little-endian 16-bit, flags zero). BLOAD/BRUN take filename only; BSAVE filename,address,length writes header with entry=load. Load/save require current free BASIC heap gap (STREND..FRETOP); loaded bytes are not reserved against subsequent BASIC allocations. BRUN calls entry immediately, RTS returns; native code must preserve BASIC state. CUBE.PRG replaces CUBE.BIN on SD. Raw binary override and standalone flags deferred. CI/browser validation pending.

Approved native execution policy (supersedes free-heap-only design): applications may reclaim BASIC RAM $0301–$BAFF without permanent reservation. Returning via RTS requires preserving BASIC state; destructive applications must invoke firmware boot instead (document and verify stable boot entry and initialization semantics). Protect firmware workspace and I/O. Implementation pending: safe destructive BRUN transfer and BLOAD return semantics; do not simply overwrite live interpreter state and resume it.

MPU API extension: $F02A MATH_EXEC takes A=command (0 unsigned 16x16, 1 signed 16x16, 2 Q8.8 sine/cosine, 3 unsigned Q8.8 divide, 4 signed Q8.8 divide, 5 reciprocal, 6 unsigned 32/16, 7 signed 32/16). Operands BFB0–3, wide numerator high word BFB8–9; quotient/product BFB4–7, wide remainder BFBA–BB (aliases sine until next command). Signed division truncates toward zero, remainder sign follows dividend; zero divisor and INT32_MIN/-1 error. $F02D MATH_TRIG A=phase byte, returns A/X sine low/high, cosine BFBC–BD. Carry set on error/busy; MATH_EXEC returns status A and preserves X/Y. Serialize MPU ownership, including IRQs; no IRQ use. Existing commands preserved; capability $7F. 3D transform API planned, not yet implemented. CI and physical validation pending.

3D API initial slice: F030 GEO_ROTATE and F033 GEO_PROJECT, XY points to writable 24-byte descriptor: signed Q8.8 XYZ words offsets 0,2,4; Y/X/Z phase bytes 6,7,8; unsigned integer focal length 9; signed integer projected offsets words 10,12; scratch 14–23. Rotate in place Y then X then Z, Q8.8 products truncate by arithmetic shift, wrap on overflow; projection requires positive depth, returns integer offsets without screen center. Caller owns MPU and descriptor; ZP06/07 preserved; A/X/Y volatile, carry on invalid depth or math error. CUBELIVE uses both entries per vertex, retaining existing face culling and GDC list. Matrix, vector, clipping and bulk APIs remain pending; CI and browser verification pending.

3D extended descriptor (55 bytes minimum): matrix columns Q8.8 at 24..41, second vector 42..47, output 48..53, count 54, packed vertices from 55 (up to 33). F036 builds matrix once from phases, preserves input XYZ; F039 transforms XYZ in place; F03C dot result at 48; F03F cross result at 48..53; F042 bulk transforms packed XYZ in place; F045 classifies segment endpoints against positive near depth at 48, mask at 50. Arithmetic wraps, caller limits ranges. Cube now builds matrix once per frame. Near-plane intersection generation, full clipping, checked wide accumulation and dedicated 3D execution regression remain outstanding. CI/browser pending.

Matrix transform and dot product accumulate raw products in signed 40-bit scratch at offsets 19..23 (internal layout), truncating once to Q8.8; existing wrap contract remains.

Hardware presentation scheduler initial slice: BF40 interval 1..4 (reset 1; writes accepted only with no pending flip; rephase and reset missed count); BF41 write snapshots counters, read phase; BF42–45 latched 32-bit VBlank count, BF46–49 latched 32-bit empty scheduled slots (interval>1). Existing BFFF ready-page request is presented only at scheduled VBlank. Both video variants and top decoders updated. CUBEMAT selects interval 2, polls GDC while processing input, queues only completed frames, restores interval 1 on exit. Automatic GDC completion chaining, presentation IRQ, RTL regression and simulator validation pending. Empty slots include idle time; not exclusively render overruns.

F045 crossing segments (mask 1 or 2) additionally return signed Q8.8 intersection XYZ at descriptor scratch 14..19; scratch 20..23 and 52..53 clobbered. Near depth and endpoints preserved. Requires 54-byte descriptor. Uses unsigned magnitude interpolation with truncation toward outside endpoint. Noncrossing segments leave intersection unspecified.
