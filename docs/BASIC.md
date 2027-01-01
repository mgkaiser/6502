# MGK BASIC language reference

MGK BASIC for the MGK-1 Personal Computer is adapted from Microsoft 6502 BASIC (OSI configuration), with machine-specific console, storage, video and sprite extensions. This reference describes the current source implementation, not every feature of later Microsoft or Commodore dialects. See [KERNAL](../firmware/KERNAL.md), [hardware](../README.md) and [regression procedure](../tests/REGRESSION.md).

## Getting started

Boot the published ROM in 8bit Studio. The banner identifies the build. Enter commands directly at OK, or prefix statements with line numbers to store a program. Re-enter a line to replace it; enter its number alone to delete it. Separate statements with a colon. Strings use double quotes; numeric literals use decimal or scientific notation. The console is 32 columns by 30 rows. Keyboard case and cursor mapping are limited.

```basic
10 FOR I=1 TO 5
20 PRINT "HELLO";I
30 NEXT I
RUN
```

## Variables and expressions

Numeric variables use the interpreter's floating-point representation. String variables end in $. Use DIM for arrays, e.g. DIM A(10), and A(3)=42. As in early Microsoft BASIC, only the first two characters of variable names are significant; avoid keyword collisions. Numeric and string types are distinct. Arithmetic operators + - * / ^, comparisons = < > <= >= <>, logical AND OR NOT, and parentheses are supported. Comparisons yield numeric truth values. Approximate math can differ from exact integers: use tolerances for computed floating-point results.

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
| LOAD filename / SAVE filename | MGK disk operations, below |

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
| GET$ | Nonblocking raw key; empty string if none, no parentheses |
| VPEEK(address) | Read VRAM byte |
| SPRBUSY(n) | Remaining movement frames, not animation status |

## Console and graphics

| Syntax | Contract |
|---|---|
| CLS | Clear text map, home cursor |
| COLOR fg,bg | Set whole text screen palette indices 0–255 |
| LOCATE x,y | Column 0–31, row 0–29 |
| VPOKE address,value | VRAM address 0–262143, byte 0–255 |
| MODE n | 0 bitmap, 1 text, 2 two-bit tiles; resets scroll, does not clear VRAM |
| PLOT x,y,color | Bitmap pixel, x 0–255, y 0–239 |
| LINE x1,y1,x2,y2,color | Inclusive line in bitmap |
| SCROLL x,y | Absolute scroll, x 0–255, y 0–239 |
| BLIT sx,sy,dx,dy,w,h | Synchronous forward rectangle copy; dimensions 1–255, both rectangles fit; overlapping copies unsafe |

Bitmap base $10000 (65536), stride 256. Palette at $3FD00 (261376), RGB triples. Text map $04000, color maps $04400/$04800, font $05000. Use MODE 1 to return to the text prompt. Graphics features primarily target browser video hardware.

```basic
10 MODE 0
20 FOR I=0 TO 239
30 LINE 0,I,255,239-I,I
40 NEXT I
50 IF GET$="" THEN 50
60 MODE 1
```

## Autonomous sprites

64 hardware descriptors, eight BASIC-managed slots (0–7). Descriptor base $3F900 (260352), stride 16. Offsets 0/1 position, 2–4 glyph address, 5 flags (bit 0 enable), 6–8 colors. Zero pixel transparent. Configure glyph and descriptor before scheduling. Coordinates are byte values 0–255. Animated glyphs are 1bpp, eight bytes per frame at $06000 (24576).

| Syntax | Meaning |
|---|---|
| SPRITE n,x,y | Set position, cancel movement, activate service slot |
| SPRMOVE n,x,y,t | Move from current position to target over 1–255 VBLANK frames |
| SPRANIM n,first,last,t | Cycle inclusive frame range 0–255, first <= last, interval 1–255 frames |
| SPRSTOP n | Stop movement and animation; does not hide sprite |
| SPRBUSY(n) | Remaining movement frames |

Movement and animation run concurrently through VBLANK IRQ source 0, independently of BASIC execution. SPRITE does not itself enable the hardware descriptor. Example:

```basic
10 B=260352
20 FOR I=0 TO 15:VPOKE B+I,0:NEXT I
30 FOR I=0 TO 7:VPOKE 24576+I,255:NEXT I
40 VPOKE B+3,96:VPOKE B+5,1:VPOKE B+6,255
50 SPRITE 0,10,20
60 SPRMOVE 0,200,100,120
70 IF SPRBUSY(0)>0 THEN 70
80 SPRSTOP 0
```

## Disk commands

| Syntax | Meaning |
|---|---|
| CATALOG | List current directory |
| SAVE "NAME.BAS" | Save tokenized program; refuses overwrite |
| LOAD "NAME.BAS" | Replace current program; clears variables |
| DELETE "NAME.BAS" | Remove file |
| MKDIR "GAMES" | Create directory |
| CHDIR "GAMES" | Enter directory |
| CHDIR ".." | Parent directory |
| RMDIR "GAMES" | Remove empty directory |

Names are single 8.3 components, letters and digits, converted to uppercase. No full paths, FORMAT, streams or overwrite. Browser SD is volatile; physical FPGA SD is not preloaded. Disk errors may appear as generic BASIC errors. Tokenized files are not guaranteed portable to other BASIC dialects or every firmware revision.

## Hardware access and memory

CPU addresses are 16-bit; PEEK/POKE use decimal addresses in BASIC. RAM $0000–$BEFF, I/O $BF00–$BFFF, banked ROM $C000–$DFFF, fixed ROM $E000–$FFFF. BASIC program starts at $0301; startup memory boundary $BB00. Avoid firmware workspaces and active BASIC state.

| Decimal | Hex | Register |
|---:|---|---|
| 49136–49140 | BFF0–BFF4 | VRAM pointer L/M/H, data, increment |
| 49141–49143 | BFF5–BFF7 | Mode, legacy arm, raster compare |
| 49144–49146 | BFF8–BFFA | Keyboard |
| 49147–49148 | BFFB–BFFC | SD SPI |
| 49149 | BFFD | ROM bank (do not change from BASIC) |
| 49150–49151 | BFFE–BFFF | Extended video data/index |
| 49024–49039 | BF80–BF8F | IRQ controller |

BPEEK/BPOKE are removed; tokens D0/D1 reserved. REU, timers, sound and physical RESTORE are future features. Do not change IRQ masks or sprite-owned state while autonomous sprites are active unless implementing your own interrupt-safe code.

## Diagnostics and examples

DEMO exits BASIC, loads standalone diagnostics into RAM and does not return; reset afterwards. To run the master BASIC regression:

```basic
CHDIR "TESTS"
LOAD "ALL.BAS"
RUN
```

ALL.BAS runs 17 assertions. Disk, keyboard and visual tests remain separate. GRAPHICS contains FAN.BAS, SCROLL.BAS, MOSAIC.BAS and sprite examples as supplied by the SD image builder. See [regression guide](../tests/REGRESSION.md) for current coverage. Known limitations include floating-point approximation, console wrapping edge cases, browser/FPGA feature differences and incomplete runtime validation of optional syntax.

## Token ABI

The following hexadecimal token assignments are locked by the build. Reserved D0/D1 are not usable commands. Source: [tokens.lock](../firmware/basic/tokens.lock).

| Token | Keyword |
|---|---|
| $80 | `END` |
| $81 | `FOR` |
| $82 | `NEXT` |
| $83 | `DATA` |
| $84 | `INPUT` |
| $85 | `DIM` |
| $86 | `READ` |
| $87 | `LET` |
| $88 | `GOTO` |
| $89 | `RUN` |
| $8A | `IF` |
| $8B | `RESTORE` |
| $8C | `GOSUB` |
| $8D | `RETURN` |
| $8E | `REM` |
| $8F | `STOP` |
| $90 | `ON` |
| $91 | `NULL` |
| $92 | `WAIT` |
| $93 | `LOAD` |
| $94 | `SAVE` |
| $95 | `DEF` |
| $96 | `POKE` |
| $97 | `PRINT` |
| $98 | `CONT` |
| $99 | `LIST` |
| $9A | `CLEAR` |
| $9B | `NEW` |
| $9C | `CLS` |
| $9D | `COLOR` |
| $9E | `LOCATE` |
| $9F | `VPOKE` |
| $A0 | `DEMO` |
| $A1 | `CATALOG` |
| $A2 | `DELETE` |
| $A3 | `MKDIR` |
| $A4 | `CHDIR` |
| $A5 | `RMDIR` |
| $A6 | `TAB(` |
| $A7 | `TO` |
| $A8 | `FN` |
| $A9 | `SPC(` |
| $AA | `THEN` |
| $AB | `NOT` |
| $AC | `STEP` |
| $AD | `+` |
| $AE | `-` |
| $AF | `*` |
| $B0 | `/` |
| $B1 | `^` |
| $B2 | `AND` |
| $B3 | `OR` |
| $B4 | `>` |
| $B5 | `=` |
| $B6 | `<` |
| $B7 | `SGN` |
| $B8 | `INT` |
| $B9 | `ABS` |
| $BA | `USR` |
| $BB | `FRE` |
| $BC | `POS` |
| $BD | `SQR` |
| $BE | `RND` |
| $BF | `LOG` |
| $C0 | `EXP` |
| $C1 | `COS` |
| $C2 | `SIN` |
| $C3 | `TAN` |
| $C4 | `ATN` |
| $C5 | `PEEK` |
| $C6 | `VPEEK` |
| $C7 | `LEN` |
| $C8 | `STR$` |
| $C9 | `VAL` |
| $CA | `ASC` |
| $CB | `CHR$` |
| $CC | `LEFT$` |
| $CD | `RIGHT$` |
| $CE | `MID$` |
| $CF | `GET$` |
| $D0 | `BPEEK` |
| $D1 | `BPOKE` |
| $D2 | `MODE` |
| $D3 | `PLOT` |
| $D4 | `LINE` |
| $D5 | `SCROLL` |
| $D6 | `BLIT` |
| $D7 | `SPRMOVE` |
| $D8 | `SPRANIM` |
| $D9 | `SPRSTOP` |
| $DA | `SPRBUSY` |
| $DB | `SPRITE` |

Browser acceptance: user confirmed DEMO 47/47 passed. Added GRAPHICS/DMASHOW.bas, automatically included in preloaded FAT16 GRAPHICS directory. Four 256×240 8bpp images generated once in VRAM, saved by command $83 into four 64 KiB REU slots, then repeatedly displayed by command $84 (61440 bytes each). CPU updates palette entry 255 during DMA, polls completion and checks status; any key during playback exits and restores original palette/text mode. Destructive to REU $00000–$3EFFF (four slots, 4 KiB gaps) and visible bitmap. Requires 256 KiB REU, browser runtime and build validation pending; no vblank synchronization, so visible transfer sweep/tearing possible. Run CHDIR "GRAPHICS", LOAD "DMASHOW.BAS", RUN from root.

BASIC DMA candidate: REUSAVE ram,reu,length; REULOAD reu,ram,length; REUVSAVE vram,reu,length; REUVLOAD reu,vram,length; REUFILL reu,length,value; REUWAIT; REUBUSY(), REUSTATUS(), REUSIZE(). Length 1–65536, hardware validates end addresses, busy start/error produces illegal quantity. VRAM/fill asynchronous, RAM stalls. Tokens DC–E4 appended. DMASHOW now uses native commands. CI and browser validation pending; standalone KERNAL API not yet implemented.

BASIC 148 and RTL 213 passed CI. Added TESTS/REU.BAS (10 assertions: capacity, fill, VRAM roundtrip across REU 64K boundary, RAM roundtrip, cross-space copy, busy/wait/status, 65536-byte fill endpoint). Destructive scratch: REU 65528–65543 and 131072–196607, VRAM 196608–196623, RAM $BC00–$BC0F disk workspace; reset after testing. Browser acceptance pending. Direct SD-to-REU loading explicitly parked at user request; next after BASIC acceptance is standalone KERNAL DMA API, then graphics command processor.

2026-12-02: GDC line integrated into both tops (FPGA legacy video still lacks other extended registers). BF3F IRQ enable bit0 latched on START, completion pulse PIC source4. KERNAL F01E START X/Y pointer to nine bytes X1,Y1,X2,Y2,color,base LMH,IRQ enable; F021 WAIT, F024 STATUS return A bits0–2 and carry on error; START rejects busy A=1/C set, preserves interrupt mask and ZP06/07. BASIC LINE now synchronous hardware on $10000, existing coordinate validation retained. TESTS/GDC.BAS expects PASS9 FAIL0; GRAPHICS/GDC.BAS visual radial lines, key returns text. Standalone RTL checks stall, busy rejection, latched color, clipping, IRQ and invalid surface; existing video tests cover actual VRAM. CI/browser/physical acceptance pending; no polygon/rectangle commands yet. SD-to-REU parked.


Temporary native/replay benchmarks retired; MODE accepts only 0–2, bank 6 reserved again. BFEC pixel divider and BFE8–EB cycle counter retained. Geometry library adds checked signed Q8.8 projection component and translation; full transforms, clipping, culling and sorting pending.


Native executable format revision: BASIC upper boundary restored to $BB00 (no permanent reservation). MGK1 header: magic, load address, entry address, payload length, flags (all four fields little-endian 16-bit, flags zero). BLOAD/BRUN take filename only; BSAVE filename,address,length writes header with entry=load. Load/save require current free BASIC heap gap (STREND..FRETOP); loaded bytes are not reserved against subsequent BASIC allocations. BRUN calls entry immediately, RTS returns; native code must preserve BASIC state. CUBE.PRG replaces CUBE.BIN on SD. Raw binary override and standalone flags deferred. CI/browser validation pending.

Approved native execution policy (supersedes free-heap-only design): applications may reclaim BASIC RAM $0301–$BAFF without permanent reservation. Returning via RTS requires preserving BASIC state; destructive applications must invoke firmware boot instead (document and verify stable boot entry and initialization semantics). Protect firmware workspace and I/O. Implementation pending: safe destructive BRUN transfer and BLOAD return semantics; do not simply overwrite live interpreter state and resume it.
