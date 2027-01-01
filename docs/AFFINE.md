# MGK-1 affine texture engine — architecture and V1 implementation

Status: V1 affine blitter implemented in the C++ emulator and the shared GDC
RTL used by both simulator and FPGA video backends. Opcode $07 is allocated
for REU GDC **list records only**; direct opcode $07 remains invalid. No
MMIO or fixed ROM entry point was added. BASIC AFFSRC/AFFDST/AFFMAT/AFFBLIT
now build and submit records synchronously; see [BASIC reference](BASIC.md#affine-texture-blits). C++ device oracle (35 vectors)
and a typed BASIC four-panel demo passed locally against the published ROM.
User macOS RTL and all CI gates passed on e6c95ca (PR #12), including
native/board guest differential. The corrected full-bounds demo and installer
pass C++ testing; requalify the updated guest differential. Physical
timing/resource fit has not been measured. Phases 2
and 3 remain designs. See the [programmer reference](PROGRAMMERS_REFERENCE.md)
and [project state](PROJECT_STATE.md).

## 1. Purpose and staged scope

One reusable indexed-texture sampler and affine-coordinate generator support three related capabilities:

1. **Affine blitter (first milestone):** draw scaled, reflected, rotated or sheared transparent bitmap objects into VRAM asynchronously. Large bosses, roadside scenery, tanks, billboards, arbitrary rectangular textures and vertical raycast wall strips are not constrained by the regular sprite glyph dimensions. Also support fullscreen rotozoom. Do not replace the 64-sprite hardware or existing copy/fill blitter.
2. **Scanline affine background (second milestone):** display an affine texture without writing a destination framebuffer. Per-line origin and increments permit perspective-like roads, floors and terrain; allow composition with regular backgrounds/sprites. Distinct from guest raster timing; coordinate changes must have defined line-latch semantics.
3. **Affine textured polygons (third milestone):** provide texture coordinates/gradients to the existing GDC polygon rasterizer and eventually the REU scene generator; reuse existing 3D transforms, clipping, sort and scheduled presentation. No perspective-correct texturing or per-pixel Z-buffer in the initial scope. Optional column-depth masking for billboard objects is separately described below.

The first milestone must be useful independently of the other two. Favor small incremental implementation, not a replacement video subsystem. The same fixed-point sampling math is used across milestones, with resource sharing only when it does not jeopardize scanout or guest-visible ordering.

## 2. First milestone: inverse mapping

For each local integer destination coordinate (i,j) within a rectangular draw region:

```
U(i,j) = U0 + i*dUdx + j*dUdy
V(i,j) = V0 + i*dVdx + j*dVdy
```

Coordinates are relative to the requested rectangle's original top-left, before clipping, and relative to the source texture's top-left texel. Integers identify sample locations; floor(U), floor(V) select the texel (nearest-neighbor with the documented floor convention; no half-texel implicit offset). Software constructs the inverse transform; hardware need not invert matrices, compute trig, or divide per pixel. Existing MPU trig/math can construct transforms; arbitrary rotation around a chosen center is expressed by adjusting U0/V0. Negative increments flip; off-diagonal increments rotate/shear; fractional increments enlarge. Zero increments are legal (constant coordinate, useful for single-column sampling).

Use signed 32-bit Q16.16 parameters (range -32768 to <32768 texels; 1.0=$00010000). Compute position and clipping setup with exact signed arithmetic and at least 48-bit intermediates/accumulators; no 32-bit wrap of accumulated coordinates. For negative fractions floor toward negative infinity (e.g. -0.25 -> -1); do not truncate toward zero. Increment U/V by dUdx/dVdx once per candidate destination pixel and row origins by dUdy/dVdy once per row; clipping advances by the skipped local positions. Use adders rather than per-pixel multipliers. Address calculations use widened unsigned arithmetic after coordinate validity checks. Define any additional hardware limits in programmer reference and tests before shipment.

### Texture sampling

- Initially VRAM-resident 8bpp indexed textures, one byte/texel; preserve palette index (no RGB conversion in blitter). Source dimensions 1..1024 by 1..1024, row stride at least width, byte stride up to 65535. Source base/stride permit atlases and subrectangles.
- Source and destination base are 18-bit VRAM offsets encoded as 24-bit little-endian values with high six bits zero. Whole declared source/destination surfaces must be below reserved sprite/palette region $3F900 (exclusive); reject arithmetic overflow or out-of-range envelope before writes. The byte envelope is base through base+(height-1)*stride+(width-1), inclusive. Separate sprite/palette registers are not valid texture/storage surfaces. No silent 18-bit wrap. Destination surface initially width 1..256, height 1..240, stride >= width, as usual for GDC displayable bitmaps; do not assume stride = width or base is onscreen.
- Independent U/V outside-texture behaviors: DISCARD (no write; default), CLAMP to closest edge, WRAP (initial hardware guarantee only power-of-two dimension per wrapped axis, floor coordinate modulo dimension, including negatives). Reject unsupported wrap sizes at validation; arbitrary modulo is future optional. DISCARD is distinct from color-key zero and active on either invalid axis.
- Optional color key compares the sampled indexed byte to an independently programmable 8-bit key (default disabled; key value arbitrary, including 0). Matching texel suppresses destination write. Disabled color key draws all indices including zero. This is binary transparency, not alpha blending, and requires no destination read. Invalid-source DISCARD likewise preserves destination.
- Destination rectangle uses signed X/Y relative to the surface, unsigned positive width/height (1..1024 each); clip against surface bounds. Empty clipped rectangles succeed without memory accesses after parameter validation. A clipped rectangle keeps original mapping phase. Caller chooses rectangle/bounding box for transformed object; rotation does not automatically expand bounds. Bounds, dimensions and reserved bits are checked even for fully clipped operations.
- V1 rejects overlapping source/destination **declared surface envelopes** (conservative, including padding). Use separate regions/pages or stage into scratch VRAM; not in-place affine memmove. Transparent objects with separate immutable source may overlay arbitrary earlier destination content. Software must not edit texture data or command list during active operation; source/destination ownership rules apply through completion. Cache/repeated-row fast paths permitted only if same observable write order, content, defined visibility and arbitration; don't suppress required writes or allow stale data between commands. No alpha blending, filtering, palette remap, compressed textures, direct REU texture reads or mipmaps initially; REU->VRAM DMA can stage assets.

## 3. GDC command-list integration (V1 ABI)

Reuse GDC REU command-list submission ($BF36 opcode 3, existing pointer/byte budget and source 4 IRQ). Existing direct 0/1/2/6, list 0/1/2/4/5/6 and FF terminator keep meanings. Allocated **list-record opcode $07**; direct $07 remains invalid in V1. No new MMIO required for first milestone; KERNAL list submit/wait/status works unchanged. The BASIC wrapper uses the same list ABI without new MMIO.

Fixed record: one opcode byte, followed by this 52-byte little-endian payload (offsets relative to payload, total record 53 bytes; all unsigned unless noted).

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

Address mode encoding 0=DISCARD, 1=CLAMP, 2=WRAP, 3=invalid. Entire record fetched and validated before its first destination write. No nested lists. Existing byte-budget/truncation, REU bounds, FF, malformed record and sticky error semantics; a failure terminates list and retains writes of prior completed records. Busy covers record decode, queued read/write and final commit; source 4 completion/error notification once per list under current IRQ policy. On reset cancel unfinished work/clear engine state according to existing GDC reset semantics; never claim rolled-back pixels. Preserve existing manual/automatic list ownership, auto-render and page-flip completion semantics. The ca65 definitions are in firmware/kernal.inc; offsets are relative to the payload (after opcode). Native applications can emit records directly; BASIC can use AFFSRC/AFFDST/AFFMAT/AFFBLIT.

### Examples (local destination coordinates)

- 2x enlargement: dUdx=dVdy=$00008000, dVdx=dUdy=0.
- 1:1 copy: dUdx=dVdy=$00010000; other steps zero.
- Mirror horizontally: U0=(srcWidth-1)<<16, dUdx=-$00010000; V0 and steps as normal.
- One raycast wall strip: rectangle width=1; U0=chosen wall texture column<<16, dUdx=dUdy=dVdx=0, dVdy=textureHeight/projectedHeight in Q16.16; original unclipped destination Y preserves phase when opening extends above screen. Source V0 selected by application.
- Rotozoom: choose inverse rotation scaled by inverse zoom, calculate top-left origin relative to desired center. Optional wrap for repeated scenery.

## 4. Scheduling, bandwidth and memory

- GDC uses the existing byte-wide VRAM access/arbitration interface. No direct guest CPU stalls for autonomous texture rendering solely because GDC is active; existing CPU accesses, REU VRAM DMA and legacy blitter ordering remain CPU > REU phase > blitter > GDC. Renderer/scanline fetch deadlines take priority according to FPGA memory-port design. In a single-port implementation reserve dedicated renderer service/bounds; in dual-port FPGA preserve independent fetch and document same-address collision behavior. Texture reads and opaque writes obey ready/grant and advance only on completed handshakes; preserve pending texel/address if write delayed. Avoid monopolizing bus during row setup. Empty/transparent candidates advance without requiring an unnecessary write. Defined reset, starvation/overrun and error behavior, no lost or duplicate transactions.
- Draw in increasing destination row then column order (opaque writes only). List order layers objects and commands; no hidden sorting in affine blitter. Rendering into a visible page can tear; recommended complete back-buffer list and scheduled flip; automatic render/presentation remains compatible.
- 256x240x60 = 3,686,400 candidate destination pixels/s. Worst-case opaque V1 consumes at least 3.6864M source byte reads + 3.6864M destination byte writes/s = 7.3728 MB/s, before address setup, descriptor/command fetch, blanking, transparency, contention and bus protocol. At 30 FPS minimum 3.6864 MB/s combined. Do not equate host emulator speed with physical bus bandwidth. Report candidate, opaque and discarded pixels, actual granted bytes, elapsed guest cycles, renderer deadline misses and frame slots. Target one candidate per two available byte transactions, not a guarantee; scale-only paths may reduce fetches with repeated texels or rows, subject to coherence.
- Default 256 KiB VRAM: two 256x240 8bpp pages consume 122,880 bytes; page spacing is 64 KiB, so reserving two aligned pages consumes 128 KiB. Remaining VRAM must also hold tile/glyph assets and texture atlas; reserve descriptor/palette top region and don't conflict with live maps or firmware. Use REU asset staging; no extra physical memory commitment without synthesis/resource validation. If three pages reserved, texture budget tighter.
- Existing schedule at 60/30/20/15 FPS; permit lower stable cadence, count missed deadlines, never advance guest clocks or drop hardware effects because host skip-presented frames. Emulator timing can be optimized but must preserve ordered observable effects and compare with RTL under deterministic input.

### V1 implementation notes and interactive demo

- Fetch the 53-byte command on the existing REU reader. Validate widened
  surface envelopes and all fields before accessing VRAM. Clipped U/V
  setup adds the skipped X and Y steps over at most 2046 clocks.
- For opaque candidates, V1 takes a granted texture read, one registered
  capture clock, and a granted write. Keyed texels skip the write; discarded
  coordinates skip both port transactions. Row origins and U/V use signed
  48-bit accumulators in RTL (64-bit in the emulator). Texture address
  calculation includes a 10-by-16-bit texel-row/stride multiplication;
  coordinate stepping does not use per-pixel multiplication. No pipeline
  throughput or synthesis resource claim.
- At 8 MHz absent contention, a full 256x240 opaque frame needs at least
  184,320 master clocks for the three candidate phases alone (about 23 ms,
  under 44 full-screen draws/s before fetch/setup/other delays). This is
  not a measured display FPS or a physical timing guarantee.
- Original four-panel BASIC source: [GRAPHICS/affine.bas](../GRAPHICS/affine.bas).
  The companion commands type this source in the guest, no SD writes:
  ```sh
  make -C emulator -j4 all
  ./build/emulator/mgk1-emu --volatile-sd --script emulator/affine-workload.txt
  ```
  Top left scale, top right mirror, bottom left rotation, bottom right shear.
  All four corners have distinct colors. The builder computes each forward
  transformed corner, sizes the inverse-mapped destination rectangle to
  the complete axis-aligned bounding box (one-pixel guard), and adjusts U0/V0
  to that rectangle origin. Pixels outside the texture are discarded.
  The guest differential asserts all 16 corner texels, including tips of
  the diamond and parallelogram beyond the former fixed 96x96 rectangle.
  Press any key to return to text. The demo uses CPU RAM $9000, REU $000000,
  texture VRAM $30000 and bitmap $10000; run in a fresh session.
  On newly generated SD media it can also be loaded after
  `CHDIR "GRAPHICS"` with `LOAD "AFFINE.BAS"`, then `RUN`.
  Add the demo to an existing shared card (close both engines first):
  ```sh
  make -C emulator headless
  python3 scripts/install_affine_demo.py
  ```
  The installer holds the shared lock, uses guest SAVE on a staged copy,
  independently LOADs/RUNs and compares the framebuffer, backs up existing
  cards before changing them, and refuses to overwrite a different
  AFFINE.BAS. It never reseeds existing user files.
- Regression: `python3 tests/affine_vectors.py --check`,
  `make -C emulator test` and `bash native/rtl-test.sh`.
  The shared vectors compare all destination bytes including padding and
  verify source preservation. Both video backends use their actual REU DMA
  and MMIO readback paths. The full guest differential adds the BASIC
  demo's complete indexed/RGB framebuffer and list bytes.

## 5. Scanline affine display (phase 2)

A separate scanout mode/layer, not repeated framebuffer blits. Source descriptor: same base, dimensions, stride, addressing and key rules as V1. Global affine mode computes line origin U0+j*dUdy, V0+j*dVdy and horizontal increments. Per-line mode provides four signed Q16.16 values per line (U_start,V_start,dUdx,dVdx) in a REU-resident line table; proposed 16*240=3840 bytes. Exact pointers, enable/priority, border/clip region and register allocations require audit. Latch table pointer/base/descriptor at VBlank, double buffer or ensure stable contents; prefetch next line within guaranteed render deadlines. No table fetch can stall an entire CPU or cause silent raster timing drift. Define line-miss fallback (transparent layer for missed line, sticky diagnostic/optional IRQ; no reuse of wrong line) and compare against existing renderer overrun policy. When color-key/discard matches, expose configured lower layer/border; regular sprite priority must be specified and preserved. Coexist with existing split/copper-whitelisted controls; line parameters must be committed before renderer's line latch, optionally scheduled by future Copper. Shared sampler may need independent pipeline/ports for GDC and scanout; renderer service always reserved. Road/floor approximation via host/CPU supplying per-line scale/origin, no per-pixel reciprocal required. No perspective-correct per-pixel mapping in this phase.

## 6. Textured polygons and 3D integration (phase 3)

Add separate typed GDC list record(s), IDs and ABI pending. Preserve solid polygon records 4/5 unchanged. Initial textured primitive: triangle with screen-space XY and per-vertex UV, or vertices plus precomputed affine screen gradients; choose representation after resource analysis. First milestone for textured geometry can compute gradients in software, using existing half-open raster coverage and top-left convention; later hardware setup computes gradients once per triangle (wide signed division, degenerate triangles draw nothing or documented error). Use inverse screen-space U/V plane with identical clipping/sample/key rules and source/destination protection. Evaluate concave polygons via triangulation with shared-edge coverage, don't infer arbitrary affine UVs on non-coplanar quads; preserve painter ordering. Optional convex planar polygons if gradients shared and UVs affine. Extend REU geometry records with UV attributes, interpolate through near-plane/viewport clipping consistently, emit triangles or verified affine planes and respect GDC vertex limits. Define split/clipping seam behavior, list capacity, resource use and saturation/error handling. Affine texture mapping is not perspective-correct: large depth-spanning triangles distort; subdivision is a valid software/hardware mitigation. True perspective correction, mipmaps, bilinear filtering and per-pixel depth buffer are separate research, not implied by this document.

### 6.1 Four-corner texture mapping (owner priority)

An affine transform maps a source rectangle to a **parallelogram**. A general
convex quadrilateral (including a trapezoid) cannot be represented by a
single affine record. Add a four-corner texture primitive to phase 3, after
scanline affine backgrounds. Specify ordered clockwise/counterclockwise
screen corners paired with the four source UV corners, clip the full bounds,
and reject degenerate, crossed or concave quadrilaterals in the initial
convex-quad API. Do not silently crop to the source rectangle or silently
reorder UVs.

- First implement textured triangles and a quad helper that splits at a
  deterministic diagonal, uses half-open shared-edge coverage, and
  interpolates UVs without cracks or double writes. This is piecewise affine:
  coordinates agree along the diagonal, gradients can differ, and a
  trapezoidal wall may exhibit visible perspective distortion.
- For stronger pseudo-3D quality, plan a projective quad mapping mode:
  U=(a*x+b*y+c)/(g*x+h*y+1), V=(d*x+e*y+f)/(g*x+h*y+1).
  Software can construct the inverse homography; explore incremental
  homogeneous coordinates with per-span reciprocal/subdivision or a hardware
  divider only after bandwidth/resource analysis. Define denominator sign,
  near-zero rejection, precision and clipping; do not imply exact perspective
  from affine interpolation. Benchmark the approximate and projective modes
  against an independent pixel oracle.
- Vertical raycast walls do not need per-pixel projective division: each
  column already knows its texture U and projected top/bottom, so use V1
  width-one scaled strips, with independently computed V step. This is
  useful now; the general quad primitive covers slanted walls, floors,
  billboards and eventual 3D faces. Add an original trapezoid/checkerboard
  and corridor test, including adjacent shared edges, clipped vertices,
  negative origin and color-key behavior.
- Include a first-class BASIC quad and texture API in the corresponding
  integration batch. See [BASIC coverage plan](BASIC_EXTENSIONS_PLAN.md).
  This is a design commitment, not yet an opcode, register or token ABI.

## 7. Raycasting and optional column-depth masking

A generic grid-based first-person raycaster benchmark (original demo assets; no recreation of any existing game). CPU performs DDA tile traversal and corrected distance/projected wall height with existing integer/Q8.8 MPU where useful; GDC list batches 256 scaled wall strips with varying U/height; sprites/billboards sorted far-to-near as transparent affine objects against an opaque wall scene. Use standard sprites/bitmap overlay for HUD. No need to implement a raycasting coprocessor to meet initial target. 256 rays/frame = 15,360 rays/s at 60 FPS (7,680 at 30 FPS); calculate measured CPU cycles/ray and GDC throughput instead of asserting target performance. Candidate 30 FPS fixed cadence first.

Proposed separate optional billboard depth-mask extension: per-frame 256 unsigned 16-bit wall-depth values (512 bytes) stored in REU and optionally cached on chip before object draws. Candidate normalized unsigned Q8.8 distance, smaller=nearer; zero reserved near bound or invalid (final encoding to be defined with CPU raycaster), explicit no-wall far sentinel, equal depth wall wins. Per-object depth compared per destination column, skip hidden columns without VRAM reads/writes (color-key still applies). Use consistent corrected distance convention across raycast and objects. This is a column visibility mask for vertical full wall columns, not a per-pixel Z-buffer or arbitrary 3D occlusion. Initial software can clip/split sprite strips into visible spans without changing V1 ABI; allocate separate descriptor/command after benchmarking. Partial-height walls and per-pixel occlusion require later design. Raycast/DDA hardware command is strictly optional future exploration.

## 8. Verification and staged acceptance

- Independent rational/integer reference oracle for signed fixed-point floor, clipping and address modes. Capture exact texture and destination bytes; compare deterministic RTL/native emulator, including preserved background. Tests: identity, non-square source/stride/atlas, upscale/downscale, 90/180/270 degree rotation plus arbitrary angle, mirror/shear/zero steps, repeated/wrapped/clamped/discarded texture coords including negatives and invalid non-power-of-two wrap, key enabled/disabled including index 0, all transparent, offscreen edge/fully clipped, original-origin clipping, extreme signed inputs, invalid dimensions/bounds/reserved region/overlap/truncated list, mixed GDC records/FF and one IRQ, CPU/DMA contention/read/write stalls, reset mid-record/final write and correct scheduled flip. Golden graphics must use original patterns, not protected game assets.
- Compare list-byte fetch, VRAM before/after, command status, IRQ and ordering (cycle-accurate where specified; disclose functional emulator approximations). Test all renderer modes and no corruption to palette/descriptors/other pages or firmware. Confirm native Mac/CI build and board RTL signoff; verify BRAM/DSP/LUT utilization, timing closure and actual hardware video before declaring FPGA acceptance.
- Demo A: transparent giant rotating/scaling object above checkerboard, fractional/clipped edge, scale-only and general affine parity.
- Demo B: original roadside scene of layered scaled billboards and polygon road, record 60/30/20/15 FPS and workload limits.
- Demo C: grid-based first-person maze with textured wall strips and transparent objects, partial wall occlusion via software clipping then optional depth mask.
- Demo D (phase 2): scanline floor/road and layered sprites, no missed scanline deadlines at validated cadence; prove input/raster events unaffected.
- Demo E (phase 3): rotating original textured cube with clipped/subdivided faces and transparent texture. Compare coverage against existing solid polygon path and demonstrate affine distortion limitations.
- Phased completion requires documentation, KERNAL/ca65 interface, native functional emulator and reference/FPGA RTL changes with tests in same feature branch. Add BASIC convenience API only after stable list ABI; no required new CPU opcode. Workload targets are goals conditional on bandwidth, synthesis and contention. 
