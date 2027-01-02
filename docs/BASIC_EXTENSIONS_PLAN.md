# BASIC hardware coverage plan

Owner decision 2027-01-01: MGK BASIC is a first-class application-development
environment, not just a shell for native programs. Make **every implemented
guest-accessible device capability** usable through documented BASIC
statements/functions, including the hardware already developed, not only the
affine engine. Keep the [language reference](BASIC.md) authoritative for
implemented syntax; this file is a coverage backlog, not a token allocation
or a promise that the proposed commands already execute.

## Coverage matrix

The [programmer reference](PROGRAMMERS_REFERENCE.md) describes the register,
descriptor and ownership contracts. Low-level PEEK/POKE and VPEEK/VPOKE remain
available but do not count as a convenient BASIC interface.

| Subsystem | Already exposed in BASIC | Remaining first-class coverage |
|---|---|---|
| Console and input | CLS, COLOR, LOCATE, GET$, MODE, PRINT/INPUT | Nonblocking key state/raw keys, safe console configuration and keyboard queue status; expose other input devices only when actually implemented. |
| CPU and system | PEEK/POKE, WAIT, USR/native entry, DEMO | CPU speed selection/status, frame/raster timing, machine/firmware capability query; safe banked/native calls without invalidating live BASIC. |
| Bitmap, palette, tile and raster | MODE, PLOT, LINE, SCROLL, VPOKE/VPEEK | Bitmap draw target/page, visible page and scheduled presentation, clear/fill/rectangles, palette RGB, tile/glyph/map/color-map definitions, map dimensions, mode split and per-line timing, VRAM block operations. |
| Hardware blitter | BLIT basic bitmap copy (blocking) | Arbitrary VRAM surfaces/stride, fill, async submit/busy/wait/status, bounds and safe overlap guidance. |
| 64 hardware sprites | SPRITE, SPRMOVE, SPRANIM, SPRSTOP, SPRBUSY for the eight firmware-managed slots | All 64 descriptors, image address, colors, 1/2bpp, enable/hide, expand, flip, priority, collision bitmap/query/clear, optional collision events; retain legacy eight-slot animation contracts, evaluate expanding service separately. |
| GDC | LINE; raw list submission via POKE | Direct outline/fill/clear, polygon point arrays, list builder and REU submission, asynchronous completion/error/query, palette-index and drawing-surface control. |
| Affine blitter | AFFSRC, AFFDST, AFFMAT, AFFBLIT (synchronous); raw $07 lists | Automatic full transformed bounds, named scale/rotate/skew/reflect with pivot, optional user clip rectangle; append to GDC list or async run/wait. |
| Expansion RAM | REUSAVE, REULOAD, REUVSAVE, REUVLOAD, REUFILL, REUWAIT, REUBUSY(), REUSTATUS(), REUSIZE() | Safer descriptor/list builders, synchronous and asynchronous modes, status/error clearing, block/asset helpers and explicit ownership of scratch memory. Avoid duplicating existing working commands. |
| Math accelerator | Software BASIC arithmetic/trig; hardware access via native wrappers/POKE | Hardware signed/unsigned 16-bit multiply, Q8.8 multiply/divide/reciprocal, 32/16 divide and remainder, hardware sine/cosine, explicit fractional/overflow/divide-by-zero behavior. Keep floating-point BASIC semantics unless explicitly documented. |
| 3D / geometry / presentation | Native geometry demos and raw REU descriptors | Vector/matrix/transform/project/clip, bulk polygon, material/light/object/scene building, sorted lists, asynchronous geometry, camera control, double-buffer/auto-render/flip and status. Provide high-level objects and REU-backed data rather than requiring hundreds of POKEs per frame. |
| Interrupts and timers | WAIT/PEEK/POKE and native IRQ API | Four timer configuration/query, raster/VBlank and completion/collision event polling or deferred BASIC event dispatch; safe acknowledge, mask and priority handling. Never run the interpreter from a hardware ISR or steal BASIC sprite-service IRQ0. |
| Persistent filesystem / native files | CATALOG, SAVE/LOAD/DELETE, MKDIR/CHDIR/RMDIR, BLOAD/BSAVE/BRUN | Complete wrappers for actually implemented KERNAL file/directory operations, useful status/errors and native binary/asset loading. OPEN/CLOSE/streaming, rename/overwrite and new storage features require actual firmware support before being advertised. |
| Scanline affine and textured triangles/quads | Raw $BF4A–59 and $08 implemented in main (PR #13); ROAD.BAS and QUAD.BAS | Affine scanout line-table construction/selection, textured quads/triangles and UV-aware 3D scenes must ship with corresponding BASIC access, documentation and tests. |

## Delivery sequence

**Prerequisite for the next substantial extension batch:** implement the
[banked BASIC extension architecture](ROADMAP.md#planned--banked-basic-extensions-2027-01-01).
Move extension handlers into reserved 8 KiB ROM banks behind fixed-ROM
call gates while preserving the bank-1 interpreter, token ABI and KERNAL.
Track per-bank and fixed-region ROM utilization; bank assignments are
provisional and token-space expansion is a separate design concern.

1. Establish a BASIC-safe descriptor/list builder and common wait/status/error
   patterns. High-level functions must not overwrite program/array/string
   memory or reserved zero page; use allocated BASIC arrays or documented
   firmware workspace and explicit REU/VRAM allocations.
2. Fill current graphics gaps: palette/bitmap pages, shape primitives,
   blitter, tile/split and all 64 hardware sprites. Add affine transforms
   and convenience bounds calculation on stable GDC V1. Ship small original
   examples and tokenized regression programs.
3. Add hardware math, geometry/scene and scheduled page presentation;
   prioritize efficient batch commands/arrays over a BASIC loop per pixel
   or per vertex.
4. Complete timers/events/system and storage/native interfaces. Extend
   coverage when future devices (scanline affine, textured geometry,
   input, FPU, Copper or expansion) become implemented, not before.

These batches can run alongside remaining affine phase 3 work; a feature is not closed
until it has a practical documented BASIC path or an explicit recorded
exception (e.g. internal ROM banking or privileged ISR implementation).

## ABI and qualification

- Audit the existing 108 token assignments and reserved values, parser
  dispatch, ROM bank space, interpreter workspace and linker map. Do not
  renumber or silently activate reserved tokens. Consider an extensible
  subcommand grammar if the token space or ROM budget makes one token per
  operation impractical. Syntax names above are illustrative, not allocated.
- Use existing KERNAL calls and list/MMIO transactions, keeping firmware
  common between emulator and both RTL targets. Avoid host-side shortcuts.
  Use consistent checking for signed coordinates, 18/24-bit addresses,
  Q16.16 coefficients, rounding, 32-bit values and zero-length transfers;
  assess exact representability in the existing four-byte BASIC float.
  Offer high/low words or typed arrays for values not exactly representable.
- BASIC wrappers generally block by default where earlier syntax promises
  it, and offer explicit asynchronous operations for long hardware work.
  Keep IRQ handlers nonreentrant: defer application-level events until
  safe interpreter boundaries. Preserve other owners' VRAM/REU/IRQ state.
- For each batch update BASIC.md, PROGRAMMERS_REFERENCE.md and ca65/KERNAL
  definitions as applicable; update token lock and fingerprint checks only
  after audit. Verify old tokenized BASIC files still LOAD/LIST/RUN and
  test ranges, bad arguments, busy/error/reset, ownership, and actual
  guest framebuffer/REU/SD effects in C++, native RTL and FPGA RTL.
- Maintain this matrix as features land. Do not mark POKE-only demos as
  first-class coverage, or claim physical FPGA timing from simulator tests.
