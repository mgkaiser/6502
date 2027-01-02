# MGK BASIC — language and extension reference

The living BASIC programmer's manual for the MGK-1 Personal Computer.
MGK BASIC is adapted from Microsoft 6502 BASIC (OSI configuration), with
MGK-specific console, graphics, keyboard, sprite, FAT16 disk, REU DMA and
native executable support. This manual describes the implemented firmware,
not every command found in other BASIC dialects or planned MGK features.
The [BASIC hardware coverage plan](BASIC_EXTENSIONS_PLAN.md) tracks the
owner-directed expansion to every implemented guest device; it does not
allocate tokens or promise unimplemented syntax.

**Maintenance contract:** update syntax, arguments, errors, examples, token
ABI and validation status here in the same change that modifies BASIC. See
[development instructions](AGENTS.md). The [Programmer's reference](PROGRAMMERS_REFERENCE.md)
is authoritative for addresses, zero page, IRQs, device timing and the
KERNAL ABI. Refer to [release gates](RELEASE_PREVIEW.md) for target qualification.

## Contents

- [Getting started](#getting-started)
- [Variables and expressions](#variables-and-expressions)
- [Standard statements](#standard-statements)
- [Functions](#functions)
- [Extension quick reference](#extension-quick-reference)
- [Console and keyboard](#console-and-keyboard)
- [Graphics and VRAM](#graphics-and-vram)
- [Autonomous sprites](#autonomous-sprites)
- [SD storage](#sd-storage)
- [REU expansion RAM and DMA](#reu-expansion-ram-and-dma)
- [Native programs](#native-programs)
- [Hardware access and memory](#hardware-access-and-memory)
- [Errors, compatibility and tests](#errors-compatibility-and-tests)
- [Token ABI](#token-abi)

## Getting started

Run the native emulator on macOS or Linux. From the repository root, after
installing the dependencies in the [emulator setup guide](../emulator/README.md):

```sh
make -C emulator -j2 all
./build/emulator/mgk1-emu
```

The window boots the committed ROM to an OK prompt. Its host status bar shows
selected CPU clock, real-time speed and FPS; it is not guest screen memory.
The normal BASIC boot has 47,103 bytes available at cold boot, and a 32-column by 30-row
text console. The separately clocked board-facing FPGA RTL also boots this
production BASIC ROM and passes the tested SD workflows through modeled SPI
pins; physical hardware qualification remains separate.

Enter immediate statements at OK, or prefix statements with line numbers to
store a program. Re-enter a line number with new text to replace it; enter
its number alone to delete it. A colon separates statements on a line.
Use uppercase keywords in examples, double quotes for strings, decimal or
scientific notation for numbers. Enter RUN to start the stored program.

```basic
10 FOR I=1 TO 5
20 PRINT "HELLO";I
30 NEXT I
RUN
```

LIST shows the program; NEW discards it. Save valuable work before NEW,
LOAD or diagnostics. SAVE and LOAD transfer tokenized programs, not plain
ASCII source listings.

## Variables and expressions

Numeric variables use the inherited floating-point representation (not an
integer-only language). Strings end in $. Only the first two variable-name
characters are significant; avoid embedded keywords. DIM allocates arrays;
for example DIM A(10), B$(5) followed by A(3)=42. Numeric and string types
are distinct. Use + for string concatenation, and parentheses for grouping.

Arithmetic: + - * / ^. Comparisons: =, <, >, <=, >=, <>; comparison results
are numeric truth values (zero false). Logical operators: AND, OR, NOT.
Use IF for conditional execution and parentheses to make precedence
unambiguous. Floating-point rounding makes exact equality unreliable for
some computed values; compare within a tolerance where appropriate.

MGK extension arguments are expressions unless otherwise noted. Address
examples in this manual use decimal inside BASIC code; $ prefixes in prose
are hexadecimal notation for hardware documentation, not a BASIC literal
syntax guarantee. Byte operands are restricted to 0–255. Expressions
converted to machine integers can truncate fractional parts; supply whole
numbers for discrete arguments.

## Standard statements

| Syntax | Purpose |
|---|---|
| LET A=expression (LET optional) | Assign numeric or string value |
| PRINT expression;expression | Output; semicolon suppresses separator/newline, comma uses print zones; ? shorthand |
| INPUT A,A$ | Read values interactively |
| DIM A(10),B$(5) | Allocate arrays |
| FOR I=1 TO 10 STEP 2 / NEXT I | Counted loop |
| IF condition THEN line or statement | Conditional execution |
| GOTO line | Branch |
| GOSUB line / RETURN | Subroutine |
| ON expression GOTO line,line | Computed branch |
| ON expression GOSUB line,line | Computed subroutine |
| DATA values / READ variables | Embedded data |
| RESTORE | Reset DATA reading position (not physical RESTORE key) |
| REM comment | Comment |
| DEF FN F(X)=expression | Define numeric function |
| END / STOP / CONT | End, suspend, resume where possible |
| RUN [line] | Execute stored program |
| LIST [range] | List program |
| NEW | Erase program |
| CLEAR | Clear variables |
| NULL n | Legacy output padding control |
| POKE address,value | CPU memory write |
| WAIT address,mask[,xor] | Wait for masked memory condition; can hang |
| LOAD filename / SAVE filename | MGK disk operations (see below) |

Standard syntax is inherited from OSI Microsoft BASIC; not every optional form above has an individual runtime regression. Do not assume later dialect features such as ELSE, WHILE, structured procedures, OPEN or PRINT#.

## Functions

| Syntax | Meaning |
|---|---|
| SGN(x), INT(x), ABS(x) | Sign, floor, magnitude |
| SQR(x), LOG(x), EXP(x) | Square root, natural log, exponential |
| SIN(x), COS(x), TAN(x), ATN(x) | Trigonometry in radians |
| RND(x) | Pseudorandom number (legacy Microsoft argument semantics) |
| PEEK(address) | Read CPU byte |
| USR(x) | Machine-language hook; configure using interpreter-specific conventions, not a general address call |
| FRE(x), POS(x) | Free memory, print position |
| LEN(s$), ASC(s$), VAL(s$) | Length, first character code, numeric conversion |
| STR$(x), CHR$(x) | Number to string, character from code |
| LEFT$(s$,n), RIGHT$(s$,n), MID$(s$,start[,length]) | Substrings; MID$ starts at 1 |
| FN F(x) | Evaluate defined function |
| TAB(n), SPC(n) | PRINT positioning and spaces |

## Extension quick reference

Every active MGK-added keyword and the MGK-specific LOAD/SAVE forms is listed
below. The detailed contracts follow. Square brackets elsewhere in this
manual denote optional syntax; they are not literal BASIC input.
Keywords marked as reserved in the ABI are not callable.

<!-- basic-extensions:start -->
| Keyword | Syntax | Purpose |
|---|---|---|
| `CLS` | `CLS` | Clear the text map and home the cursor. |
| `COLOR` | `COLOR fg,bg` | Set text foreground/background palette indices (0–255). |
| `LOCATE` | `LOCATE x,y` | Move cursor; x=0–31, y=0–29. |
| `GET$` | `GET$` | Nonblocking single-character key read; empty string if none. |
| `DEMO` | `DEMO` | Leave BASIC for firmware diagnostics; reset to return. |
| `MODE` | `MODE n` | 0 bitmap, 1 text, 2 two-bit tile; reset scroll. |
| `VPOKE` | `VPOKE address,value` | Write one VRAM byte; address=0–262143, value=0–255. |
| `VPEEK` | `VPEEK(address)` | Read one VRAM byte; same address range. |
| `PLOT` | `PLOT x,y,color` | Write pixel to BASIC bitmap. |
| `LINE` | `LINE x1,y1,x2,y2,color` | Draw inclusive line using GDC; waits for completion. |
| `SCROLL` | `SCROLL x,y` | Set absolute pixel scroll. |
| `BLIT` | `BLIT sx,sy,dx,dy,w,h` | Forward rectangular bitmap copy; waits for completion. |
| `AFFSRC` | `AFFSRC base,w,h,stride` | Initialize an affine texture and reset destination and matrix defaults. |
| `AFFDST` | `AFFDST base,w,h,stride` | Select an affine destination surface. |
| `AFFMAT` | `AFFMAT u,v,ux,vx,uy,vy` | Set the inverse affine transform with ordinary signed BASIC numbers. |
| `AFFBLIT` | `AFFBLIT reu,x,y,w,h,flags,key` | Draw a clipped affine rectangle using 54 caller-owned REU bytes; wait for completion. |
| `SPRITE` | `SPRITE n,x,y` | Position managed sprite; cancel movement, arm service. |
| `SPRMOVE` | `SPRMOVE n,x,y,t` | Move managed sprite to target in t VBLANK frames. |
| `SPRANIM` | `SPRANIM n,first,last,t` | Cycle inclusive frames; t VBLANK frames between changes. |
| `SPRSTOP` | `SPRSTOP n` | Stop managed movement and animation, without hiding. |
| `SPRBUSY` | `SPRBUSY(n)` | Remaining movement frames; zero when finished. |
| `CATALOG` | `CATALOG` | Print current directory contents. |
| `SAVE` | `SAVE filename$` | Create tokenized BASIC program file; no overwrite. |
| `LOAD` | `LOAD filename$` | Replace program and clear variables on success. |
| `DELETE` | `DELETE filename$` | Delete a file. |
| `MKDIR` | `MKDIR dirname$` | Create a directory. |
| `CHDIR` | `CHDIR dirname$` | Change directory; "." current, ".." parent. |
| `RMDIR` | `RMDIR dirname$` | Remove an empty directory. |
| `REUSAVE` | `REUSAVE ram,reu,length` | CPU RAM to REU. |
| `REULOAD` | `REULOAD reu,ram,length` | REU to CPU RAM. |
| `REUVSAVE` | `REUVSAVE vram,reu,length` | VRAM to REU. |
| `REUVLOAD` | `REUVLOAD reu,vram,length` | REU to VRAM. |
| `REUFILL` | `REUFILL reu,length,value` | Fill REU with byte value 0–255. |
| `REUWAIT` | `REUWAIT` | Wait until REU idle; report error if set. |
| `REUBUSY` | `REUBUSY()` | 1 busy; 0 idle. |
| `REUSTATUS` | `REUSTATUS()` | Read raw REU status bitmap. |
| `REUSIZE` | `REUSIZE()` | REU capacity in bytes. |
| `BLOAD` | `BLOAD filename$` | Load MGK1 native payload at header address. |
| `BSAVE` | `BSAVE filename$,address,length` | Create MGK1 native file, entry=load address. |
| `BRUN` | `BRUN filename$` | Load native payload and jump to header entry. |
<!-- basic-extensions:end -->

## Console and keyboard

CLS clears the text map and homes the cursor. COLOR sets the screen's
text colors; color values are palette indices, not RGB triples. LOCATE
positions the text cursor (column, row) starting at zero. CLS is not a
general bitmap or REU clear. PRINT, INPUT and the firmware's text
console are designed for the boot text mode.

GET$ is an expression with **no parentheses**. It consumes a pending raw
keyboard byte, returns a one-character string, or "" when the keyboard FIFO
is empty. Use polling without blocking for interactive programs. INPUT
instead waits for a line and parses the requested values. Not all host keys
have a guest code; do not assume PC key names are strings delivered to BASIC.
The physical RESTORE request is separate from the DATA RESTORE statement;
it requests a safe interpreter stop at a firmware polling point.

```basic
10 CLS:COLOR 255,0:LOCATE 0,0
20 PRINT "PRESS Q TO QUIT"
30 K$=GET$
40 IF K$="" THEN 30
50 IF K$="Q" THEN END
60 PRINT K$;
70 GOTO 30
```

## Graphics and VRAM

The visible screen is 256×240 pixels. MODE 0 selects the standard 8bpp
bitmap, MODE 1 returns to 1bpp tile/text, MODE 2 selects 2bpp tiles.
MODE sets bitmap base $10000 and resets scroll; it does **not** clear VRAM or
restore arbitrary user modifications to text maps, fonts or palette.
Use MODE 1 before returning to text output.

| Region | Hex VRAM address | Decimal start | Purpose |
|---|---|---:|---|
| Text map | $04000 | 16384 | 32×30 character codes |
| Foreground map | $04400 | 17408 | Per-cell color |
| Background map | $04800 | 18432 | Per-cell color |
| Font | $05000 | 20480 | Console glyphs |
| Sprite frame area | $06000 | 24576 | BASIC sprite animation convention |
| BASIC bitmap | $10000 | 65536 | 61,440 visible bytes, stride 256 |
| Hardware sprite table | $3F900 | 260352 | 64 × 16-byte descriptors |
| Palette | $3FD00 | 261376 | 256 RGB triples |

VPOKE and VPEEK accept an 18-bit address (0–262143); they set the VRAM
port address and increment register as a side effect. Addresses are VRAM,
not CPU RAM. Avoid writing firmware-owned text/font areas unintentionally.
Palette entry N starts at 261376+3*N, in red, green, blue order.

PLOT and LINE always target the fixed BASIC bitmap at $10000, not whichever
page a native program has selected. Valid X is 0–255, Y 0–239, color 0–255.
PLOT writes a byte at 65536+256*Y+X. LINE uses the hardware GDC and waits
before returning; it reports a GDC failure as an illegal quantity error.
SCROLL accepts absolute X=0–255, Y=0–239; MODE resets both offsets.

BLIT takes source X/Y, destination X/Y, width and height, in that order.
Both rectangles must fit entirely inside the 256×240 bitmap. Width and
height must be 1–255. It copies forward and waits for the blitter; use
nonoverlapping rectangles, not overlapping moves that require memmove
semantics. These helpers are not generic arbitrary-page graphics routines.

```basic
10 MODE 0
20 FOR I=0 TO 239
30 LINE 0,I,255,239-I,I
40 NEXT I
50 IF GET$="" THEN 50
60 MODE 1
```

Direct hardware page flips, collision status, additional GDC operations
(rectangles, fills, command lists and polygons), geometry and the integer
math accelerator are available through documented MMIO and KERNAL services,
not separate BASIC keywords. See [hardware access](#hardware-access-and-memory)
and the [Programmer's reference](PROGRAMMERS_REFERENCE.md).

### Affine texture blits

Use ordinary BASIC numeric expressions, not register POKEs or manually
serialized fixed-point bytes. Start each texture setup with `AFFSRC`.
It resets the destination to the BASIC bitmap ($10000, 256×240, stride
256) and the transform to identity. `AFFDST` optionally selects another
8bpp destination, and `AFFMAT` optionally sets the inverse transform. Both
settings persist for subsequent draws until the next AFFSRC. Configure the
source again after a reset or failed setup; this is firmware scratch, not
a saved BASIC variable.

- Source dimensions 1–1024; destination surface width 1–256 and height
  1–240; strides are bytes per row, at least the width, at most 65535.
  Base addresses are 18-bit VRAM offsets. The two full surface envelopes
  must be disjoint and below $3F900.
- AFFMAT describes source coordinates relative to the original destination
  rectangle: U=u+i*ux+j*uy, V=v+i*vx+j*vy. Coefficients must be in
  [-32768,32768); firmware converts the BASIC 24-bit mantissa to signed
  Q16.16, truncating toward zero, with ordinary BASIC precision. Hardware
  floors sample coordinates, even negative ones. Identity is 0,0,1,0,0,1.
- AFFBLIT destination x/y are signed -32768..32767; width/height 1–1024.
  Draws clip to the destination surface. Integer arguments truncate toward
  zero for signed coordinates and follow existing unsigned BASIC integer
  conversion elsewhere. Flags: bit 0 enables transparent palette index
  key; bits 2:1 select U mode and bits 4:3 select V mode (0 discard,
  1 clamp, 2 wrap; wrap requires power-of-two texture dimension).
  Reserved bits and mode 3 are invalid. Supply key=0 if disabled.
- The first argument is the start of **54 disposable bytes in REU**, owned
  by the caller (e.g. 4096 if free). The firmware writes one record and
  FF terminator there, then submits GDC list opcode 3 and waits. No
  hidden REU allocation. REU and GDC must be idle; IRQ-driven clients must
  not simultaneously reconfigure them. Out-of-range arguments,
  incompatible surfaces, busy DMA/GDC, or hardware errors report illegal
  quantity; the scratch record may already have been written. A failed
  setup can partially change the configuration; reissue AFFSRC.
- This is a synchronous convenience API through the existing engine.
  Explicit list construction remains available for batches/asynchronous
  submission. Automatic transformed bounds, named scale/rotate helpers
  and textured polygons remain future work.

Example: after filling a tightly packed 8×8 texture at VRAM $30000,
draw it at twice its original size using color 0 as transparent:

```basic
10 MODE 0
20 AFFSRC 196608,8,8,8
30 AFFMAT 0,0,.5,0,0,.5
40 AFFBLIT 4096,80,60,16,16,1,0
```

The original [low-level affine demo](../GRAPHICS/affine.bas) remains
available for byte-record examples. See [AFFINE.md](AFFINE.md) for the
record definition and the existing persistent-card installer.
The new TESTS/AFFINE.BAS covers identity, fractional/mirrored transforms,
negative destination clipping, transparency and a custom destination stride.

Textured triangles (list $08) and convex quads (two $08 records) use
the same REU list interface. Scanline affine mode 3 is configured by
POKE to $BF4A–$BF59 and selected through the hardware mode/split registers;
BASIC MODE currently supports only 0–2. Run the new ROAD.BAS and QUAD.BAS
examples in GRAPHICS. Install onto the shared card with
`python3 scripts/install_affine_demo.py --demo road` and
`python3 scripts/install_affine_demo.py --demo quad`. The first-class
BASIC commands for these and the other hardware features remain tracked
in [BASIC_EXTENSIONS_PLAN.md](BASIC_EXTENSIONS_PLAN.md).


## Autonomous sprites

Hardware provides 64 descriptors. BASIC's interrupt-driven movement and
animation service manages only indices 0–7. Configure the hardware glyph
and descriptor before displaying the sprite. Sprite coordinates are byte
values 0–255 (off-screen portions are clipped); the renderer supports 1bpp
and 2bpp patterns. For details of flags, expansion, flips, transparency,
priority and collision registers use the [video specification](PROGRAMMERS_REFERENCE.md#4-video-and-vram).

Each descriptor is 16 bytes at 260352+16*n. Offsets 0,1 are X,Y; offsets
2–4 are the glyph address (low/middle/high); offset 5 contains flags
(bit 0 enable); offsets 6–8 contain colors. A zero pixel code is
transparent, not necessarily palette index zero. BASIC SPRITE sets
position, cancels movement and arms the service; it does not enable the
descriptor. SPRMOVE interpolates from the current software position to the
target over t=1–255 VBLANK frames. SPRANIM sequences frames first–last
inclusive, each 0–255, first <= last, every t=1–255 VBLANK frames;
the BASIC animation convention is 8-byte 1bpp glyphs at $06000+8*frame.
SPRBUSY reports remaining **movement** frames (0–255), not animation status.
SPRSTOP cancels both operations without hiding the descriptor; clear its
enable bit separately to hide it.

Movement and animation can run concurrently while BASIC continues. The
firmware owns IRQ source 0 and the eight service records at $BB00–$BB7F.
Do not replace the IRQ mask or overwrite those records while using these
commands. Native code may manage other descriptors independently.

```basic
10 B=260352
20 FOR I=0 TO 15:VPOKE B+I,0:NEXT I
30 FOR I=0 TO 7:VPOKE 24576+I,255:NEXT I
40 VPOKE B+3,96:VPOKE B+5,1:VPOKE B+6,255
50 SPRITE 0,10,20
60 SPRMOVE 0,200,100,120
70 IF SPRBUSY(0)>0 THEN 70
80 SPRSTOP 0
90 VPOKE B+5,0
```

This example overwrites sprite 0 and its glyph; see
[SPACE.BAS](../GRAPHICS/SPACE.bas) for the original animated-sprite demo.

## SD storage

The supplied SD card is a 4 MiB raw FAT16 image. Filename arguments are
string expressions such as "HELLO.BAS" or N$. A single 8.3 component
contains letters/digits (case converted to uppercase), up to 8 base
characters and an optional 1–3-character extension. CHDIR accepts "." and
".." (root's parent is root). Use successive CHDIR calls instead of full
paths. There is no BASIC directory-string API, stream OPEN/CLOSE/PRINT#,
FORMAT, append, rename or overwrite command.

CATALOG prints the current directory. SAVE creates a file containing the
current tokenized BASIC program and refuses to overwrite existing files.
LOAD replaces the program and clears variables on successful return.
DELETE removes a file; MKDIR creates a directory; RMDIR removes an empty
directory. Failures usually become the interpreter's illegal quantity
error. Disk failures can partially transfer data; use backups and do not
treat failed writes as transactions. Do not depend on an arbitrary
PC-formatted SD card being compatible.

Example from the root on a fresh/isolated image (HELLO.BAS must not exist):

```basic
NEW
10 PRINT "HELLO FROM MGK-1"
SAVE "HELLO.BAS"
CATALOG
NEW
LOAD "HELLO.BAS"
RUN
```

The interactive native emulator and native Verilator window share
**build/sdcard.img** by default. A missing image is seeded from the
committed preload; an existing image is retained, not automatically
updated with new demos. Close one program before starting the other
(exclusive writer lock); exit cleanly and back up the card. The headless,
scripted and bounded regression workloads use volatile media by default.
Use --volatile-sd for a disposable interactive card, or --sd-image PATH
for an explicitly isolated persistent image.

To see the supplied demos, boot to root on a fresh card:

```basic
CHDIR "GRAPHICS"
CATALOG
LOAD "GDC.BAS"
RUN
```

Return to root with CHDIR "..". The FPGA's physical SPI slot will use
actual media. The board-facing Verilator fixture passes original-firmware
boot, disk operations and byte-identical persistent SD image handoff through
the actual SPI pins; physical SD card operation is not yet established.
Both native-Verilator and board-facing differential CI passed against the emulator.

## REU expansion RAM and DMA

The REU is a separate byte-addressed RAM space, default capacity 262144
bytes (256 KiB); REUSIZE() reports actual capacity. It is not ordinary
PEEK/POKE memory, a bank-switched RAM window or SD storage. Treat its
contents as scratch unless your program owns them; do not assume physical
power-on contents or persistence across application launches.

The five operations use the argument order in the quick reference:
SAVE copies host RAM/VRAM **to** REU, LOAD copies REU **to** host RAM/VRAM;
FILL writes a repeated byte to REU. CPU RAM is addressed 0–48895
($0000–$BEFF); CPU DMA must not cross into I/O/ROM. VRAM range is
0–262143. REU arguments fit 24 bits but both endpoints must fit the
actual capacity. All lengths are 1–65536 bytes; the device encodes 65536
as a zero length, but BASIC requires 65536, not zero. Guard against writes
to active BASIC state, firmware scratch, display tables or a different
application's REU allocations.

RAM DMA stalls the CPU; video DMA and fill can proceed asynchronously
while BASIC executes. A new command submitted while the REU is busy is
rejected. REUWAIT waits until idle and raises illegal quantity on error;
an invalid request can raise illegal quantity on submission. Poll
REUBUSY() or use REUWAIT before examining results or starting another
transfer. REUSTATUS() returns the raw status byte:

| Bit | Value | Meaning |
|---:|---:|---|
| 0 | 1 | Busy |
| 1 | 2 | Done |
| 2 | 4 | Error |

REUSTATUS() and REUBUSY() do not acknowledge completion. A successful
completed transfer normally returns status 2; the full register/W1C rules
are in the [REU specification](PROGRAMMERS_REFERENCE.md#6-reu-dma-and-geometry).

Example using scratch REU bytes 0–15 and VRAM $30000–$3000F (destructive
to those ranges):

```basic
10 PRINT "REU BYTES=";REUSIZE()
20 REUFILL 0,16,42
30 REUWAIT
40 REUVLOAD 0,196608,16
50 REUWAIT
60 PRINT VPEEK(196608);REUSTATUS()
```

The [REU regression](../tests/basic/REU.bas) includes a 64 KiB transfer
and crossing a 64 KiB address boundary. [DMASHOW.BAS](../GRAPHICS/DMASHOW.bas)
generates four bitmap pages, saves them in REU, and plays them back; it
overwrites REU $00000–$3EFFF and the visible bitmap, and restores text
mode/palette when a key is pressed. There is no native BASIC direct
disk-to-REU transfer. Geometry accelerator commands use REU descriptors
through MMIO/KERNAL rather than these five DMA verbs.

## Native programs

BLOAD and BRUN accept an MGK1 executable filename only, not a raw address
override. BSAVE accepts filename, load address and payload length; it creates
a native file with entry equal to the load address. It refuses overwrite.
The executable header is 12 bytes, with all 16-bit fields little-endian:

| Offset | Bytes | Meaning |
|---:|---:|---|
| 0 | 4 | ASCII MGK1 |
| 4 | 2 | Load address |
| 6 | 2 | Entry address |
| 8 | 2 | Payload length (nonzero) |
| 10 | 2 | Flags (zero) |
| 12 | length | Native machine-code payload |

Current implementation permits native load/save only in the current
free BASIC heap gap [STREND,FRETOP), practically inside $0301–$BAFF.
Length and addresses are 16-bit. A valid executable entry must lie inside
the loaded payload. BLOAD does **not** reserve its memory against later
BASIC program edits, variable/array allocation or growing strings. BRUN
loads then jumps to the entry, and RTS returns to the interpreter; native
code must preserve BASIC-owned state, stack and required firmware
conventions. A future destructive/full-RAM execution policy is not
implemented. Raw binary override and standalone flags are not supported.

Try a shipped executable from root using freshly booted BASIC:

```basic
CHDIR "GRAPHICS"
BRUN "CAMERA.PRG"
```

Escape or Q exits CAMERA. Use the
[programmer's reference](PROGRAMMERS_REFERENCE.md#9-disk-and-executable-files)
and [KERNAL assembler include](../firmware/kernal.inc) for native programs.
Do not call private interpreter labels or commit programs that overwrite
live BASIC state. USR(x) is an inherited interpreter hook, not BRUN
and not a generic arbitrary-address call.

## Hardware access and memory

PEEK(address) and POKE address,value access the 16-bit CPU bus, not VRAM
or REU; POKE can change device state. WAIT address,mask[,xor] polls
memory until the masked condition is nonzero; it can hang indefinitely
if the hardware condition never occurs. Always follow MMIO ownership
and timing documented in the [Programmer's reference](PROGRAMMERS_REFERENCE.md).

| CPU address | Purpose |
|---|---|
| $0000–$00FF | Zero page (interpreter/firmware state) |
| $0100–$01FF | Hardware stack |
| $0200–$0300 | Firmware/BASIC scratch and program marker |
| $0301–$BAFF | BASIC program, variables, arrays, free heap, strings |
| $BB00–$BEFF | Firmware workspaces |
| $BF00–$BFFF | I/O registers |
| $C000–$DFFF | Banked ROM |
| $E000–$FFFF | Fixed ROM, KERNAL and vectors |

Examples of selected interfaces (not a replacement for the full map):

| Hex | Decimal | Interface |
|---|---|---|
| $BF26–$BF34 | 48934–48948 | Blitter |
| $BF36–$BF3F | 48950–48959 | GDC |
| $BF80–$BF8F | 49024–49039 | IRQ controller |
| $BFB0–$BFBF | 49072–49087 | Integer/fixed-point math |
| $BFC0–$BFCF | 49088–49103 | REU and geometry |
| $BFF0–$BFF4 | 49136–49140 | VRAM address/data/increment |
| $BFF5–$BFF7 | 49141–49143 | Video mode/legacy arm/raster |
| $BFF8–$BFFA | 49144–49146 | Keyboard |
| $BFFB–$BFFC | 49147–49148 | SD SPI |
| $BFFD | 49149 | ROM bank (do not switch from BASIC) |
| $BFFE | 49150 | Reserved |
| $BFFF | 49151 | Bitmap page flip and status |

Do not POKE into zero page, the stack, live BASIC data or firmware
workspaces unless writing a deliberately integrated native routine.
The BASIC wrappers for BPEEK/BPOKE are reserved token placeholders
that raise illegal quantity; banked RAM was replaced with REU DMA.

## Errors, compatibility and tests

The interpreter inherits its standard errors (syntax, type mismatch,
illegal quantity, divide by zero, out of memory, etc.). Extension range
errors, unavailable/invalid native files, failed disk commands, busy or
invalid DMA requests and failed GDC LINE operations can report the generic
illegal quantity error. A BASIC error is not a promise of rollback.
DEMO exits BASIC to standalone diagnostics; save first and reset afterwards.

Do not assume later dialect commands (ELSE, WHILE, OPEN, PRINT#, etc.).
Sound, standalone destructive native execution, direct SD-to-REU,
and proposed FPU/MGK# functionality have no active BASIC keywords in this
revision. The affine BASIC wrappers submit GDC REU lists internally. The token ABI is MGK-specific, so saved files are not
guaranteed interoperable with other dialects. Standard optional forms
listed above are source-derived inherited syntax, not individually tested
in every case.

The published emulator and native RTL differential suite passed the
original five BASIC workload suites and compared indexed VRAM, command
lists and isolated SD images. This is functional evidence, not a claim
of cycle-exact emulation or physical FPGA operation. The board-facing RTL
peripheral and full-firmware differential regressions have passed in Linux CI
and the user's native macOS Verilator 5.054 run at e954723. All 43 BASIC
assertions, indexed/RGB graphics, sprites, REU pages and persistent SD
handoff matched for the tested workloads.
Run from root on isolated media:

| Guest workload | Expected result / purpose |
|---|---|
| TESTS/ALL.BAS | PASS 17 FAIL 0: math, loop, strings, VRAM and bank |
| TESTS/REU.BAS | PASS 10 FAIL 0: DMA, bounds-related cases, 64 KiB fill; overwrites test scratch including disk buffer; reset afterward |
| TESTS/LIST.BAS | PASS 5 FAIL 0: GDC list |
| GRAPHICS/MATHHW.BAS | PASS 6 FAIL 0: math MMIO |
| GRAPHICS/DIVHW.BAS | PASS 5 FAIL 0: division |
| TESTS/DISK.BAS, INPUT.BAS, KEYBOARD.BAS, WRAP.BAS | Separate disk, interactive input and console tests |
| GRAPHICS/GDC.BAS, GDCLIST.BAS, SPACE.BAS, DMASHOW.BAS | Visual graphics, sprites, lists and REU demos; use key exit |
| GRAPHICS/CUBELIVE.PRG, CAMERA.PRG | Native math/geometry demos; Escape returns to BASIC |

```basic
CHDIR "TESTS"
LOAD "ALL.BAS"
RUN
```

Host-side checks from the repository root:

```sh
python3 scripts/check_basic_reference.py
bash emulator/test.sh
bash native/rtl-test.sh
bash native/differential-test.sh
bash native/fpga-test.sh --boot-only
bash native/fpga-test.sh
```

See [regression procedure](../tests/REGRESSION.md) and the
[emulator guide](../emulator/README.md) for prerequisites. Test scripts
write the familiar build/results.txt path. The manual checker verifies
token coverage and audited BASIC sources, not runtime semantics; retain
relevant program and cross-target regression tests.

## Token ABI

The table contains every assignment in
[firmware/basic/tokens.lock](../firmware/basic/tokens.lock). Token IDs are
hexadecimal. Standard denotes inherited keywords/operators (including
grammar fragments), MGK denotes extensions or MGK-specific LOAD/SAVE,
and Reserved means the keyword token is retained for ABI compatibility
but is not an active command. The ROM builder verifies its keyword table
against the lock file. Append new tokens rather than silently renumbering
old ones; audit saved program compatibility.

<!-- basic-tokens:start -->
| Token | Keyword | Class |
|---|---|---|
| $80 | `END` | Standard |
| $81 | `FOR` | Standard |
| $82 | `NEXT` | Standard |
| $83 | `DATA` | Standard |
| $84 | `INPUT` | Standard |
| $85 | `DIM` | Standard |
| $86 | `READ` | Standard |
| $87 | `LET` | Standard |
| $88 | `GOTO` | Standard |
| $89 | `RUN` | Standard |
| $8A | `IF` | Standard |
| $8B | `RESTORE` | Standard |
| $8C | `GOSUB` | Standard |
| $8D | `RETURN` | Standard |
| $8E | `REM` | Standard |
| $8F | `STOP` | Standard |
| $90 | `ON` | Standard |
| $91 | `NULL` | Standard |
| $92 | `WAIT` | Standard |
| $93 | `LOAD` | MGK |
| $94 | `SAVE` | MGK |
| $95 | `DEF` | Standard |
| $96 | `POKE` | Standard |
| $97 | `PRINT` | Standard |
| $98 | `CONT` | Standard |
| $99 | `LIST` | Standard |
| $9A | `CLEAR` | Standard |
| $9B | `NEW` | Standard |
| $9C | `CLS` | MGK |
| $9D | `COLOR` | MGK |
| $9E | `LOCATE` | MGK |
| $9F | `VPOKE` | MGK |
| $A0 | `DEMO` | MGK |
| $A1 | `CATALOG` | MGK |
| $A2 | `DELETE` | MGK |
| $A3 | `MKDIR` | MGK |
| $A4 | `CHDIR` | MGK |
| $A5 | `RMDIR` | MGK |
| $A6 | `TAB(` | Standard |
| $A7 | `TO` | Standard |
| $A8 | `FN` | Standard |
| $A9 | `SPC(` | Standard |
| $AA | `THEN` | Standard |
| $AB | `NOT` | Standard |
| $AC | `STEP` | Standard |
| $AD | `+` | Standard |
| $AE | `-` | Standard |
| $AF | `*` | Standard |
| $B0 | `/` | Standard |
| $B1 | `^` | Standard |
| $B2 | `AND` | Standard |
| $B3 | `OR` | Standard |
| $B4 | `>` | Standard |
| $B5 | `=` | Standard |
| $B6 | `<` | Standard |
| $B7 | `SGN` | Standard |
| $B8 | `INT` | Standard |
| $B9 | `ABS` | Standard |
| $BA | `USR` | Standard |
| $BB | `FRE` | Standard |
| $BC | `POS` | Standard |
| $BD | `SQR` | Standard |
| $BE | `RND` | Standard |
| $BF | `LOG` | Standard |
| $C0 | `EXP` | Standard |
| $C1 | `COS` | Standard |
| $C2 | `SIN` | Standard |
| $C3 | `TAN` | Standard |
| $C4 | `ATN` | Standard |
| $C5 | `PEEK` | Standard |
| $C6 | `VPEEK` | MGK |
| $C7 | `LEN` | Standard |
| $C8 | `STR$` | Standard |
| $C9 | `VAL` | Standard |
| $CA | `ASC` | Standard |
| $CB | `CHR$` | Standard |
| $CC | `LEFT$` | Standard |
| $CD | `RIGHT$` | Standard |
| $CE | `MID$` | Standard |
| $CF | `GET$` | MGK |
| $D0 | `BPEEK` | Reserved |
| $D1 | `BPOKE` | Reserved |
| $D2 | `MODE` | MGK |
| $D3 | `PLOT` | MGK |
| $D4 | `LINE` | MGK |
| $D5 | `SCROLL` | MGK |
| $D6 | `BLIT` | MGK |
| $D7 | `SPRMOVE` | MGK |
| $D8 | `SPRANIM` | MGK |
| $D9 | `SPRSTOP` | MGK |
| $DA | `SPRBUSY` | MGK |
| $DB | `SPRITE` | MGK |
| $DC | `REUSAVE` | MGK |
| $DD | `REULOAD` | MGK |
| $DE | `REUVSAVE` | MGK |
| $DF | `REUVLOAD` | MGK |
| $E0 | `REUFILL` | MGK |
| $E1 | `REUWAIT` | MGK |
| $E2 | `REUBUSY` | MGK |
| $E3 | `REUSTATUS` | MGK |
| $E4 | `REUSIZE` | MGK |
| $E5 | `BLOAD` | MGK |
| $E6 | `BSAVE` | MGK |
| $E7 | `BRUN` | MGK |
| $E8 | `AFFSRC` | MGK |
| $E9 | `AFFDST` | MGK |
| $EA | `AFFMAT` | MGK |
| $EB | `AFFBLIT` | MGK |
<!-- basic-tokens:end -->

### Implementation audit

The following source fingerprints are maintained by
scripts/check_basic_reference.py. Review actual changes, update this
manual and any regression first, then run the checker with
--refresh-fingerprints. The hashes are Git blob SHA-1 identifiers, not
a substitute for reviewing behavior or testing.

<!-- basic-sources:start -->
| Source | Audited blob |
|---|---|
| `build_basic.py` | `a4ef2a5220037cede2bf7ac65f48b8cdd422e4ed` |
| `firmware/basic/extensions.s` | `1240fa1d750864bc690c96734c347c2b959a27d9` |
| `firmware/console.s` | `40a6df8e60a81443e5e3b7c5488c17b2893c9349` |
| `firmware/sd.s` | `f6181eff3cb9410c391d85d71e262e6178c6f68c` |
<!-- basic-sources:end -->
