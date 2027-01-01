# Geometry interfaces

**Current implementation:** the shared REU RTL and independent C++ emulator support the complete command set described below, including automatic GDC submission and scheduled presentation. Historical phase notes below describe development checkpoints, not present limitations. See [programmer reference §6](../docs/PROGRAMMERS_REFERENCE.md#6-reu-dma-and-geometry) for the current register contract and qualification status. Projection screen XY and focal/center are integer pixels, near depth and output Z are Q8.8 (the early standalone description is superseded). The sorted-object prepass uses the same 122-byte record stride as the rendering pass. The functional emulator schedules chunk completion at estimated master-clock deadlines, not individual RTL cycles.

Existing firmware F036 matrix, F039 transform, F03C dot, F03F cross, F042 bulk and F045 segment intersection use the extended descriptor documented in [KERNAL.md](../firmware/KERNAL.md). CUBEMAT contains demo-local convex quad near clipping, projected winding, face depth sort, uniform scale and translation. These are not yet callable KERNAL polygon services.

## Phase 5.1 hardware contract

Matrix is column-major signed Q8.8, low 16 bits row 0 column 0. Vertex and translation pack X,Y,Z from low to high. Result = floor(matrix * vertex / 256) + translation per component, checked against signed 16-bit range. Start accepted when idle; inputs latched. Busy lasts nine MAC clocks on success; done/error sticky until next accepted start. On error previous result retained. No REU or MMIO integration yet.

## Bulk controller

Packed little-endian XYZ records (6 bytes each), 16-bit vertex count, 24-bit source/destination, capacity parameter A. Zero count succeeds. Identical source/destination supports in-place processing; partial overlap rejected. Request held until ready/fault. Completed count excludes partially written vertex on bus fault. Matrix and translation latched at start. Integration with physical REU pending.

## REU port integration

Bulk controller byte request/address/write/data interface connects to a dedicated REU memory port. REU accepts one byte request when its DMA engine is idle, returns registered read data or write acknowledgement, and rejects out-of-range addresses. Bulk engine deasserts request for one cycle between bytes. Engine is instantiated in simulator and FPGA tops but held inactive until CPU register interface is added.

Bulk controller test covers two-vertex disjoint output, in-place transform and partial-overlap rejection. REU command/register integration is pending.

## REU geometry command

Registers $BFC D, $BFC E and $BFC F hold an 18-bit descriptor pointer (low byte, middle byte, high two bits). Write bit 7 to $BFC F to start. Descriptor is 32 bytes: source address (3), destination address (3), vertex count (2), column-major 3x3 signed Q8.8 matrix (18), translation XYZ (6). Status at $BFC0: bit 0 busy, bit 1 done, bit 2 error. Vertex records are little-endian XYZ words (6 bytes each). The descriptor is copied before bulk execution.

## REU geometry command

Registers $BFC D/E/F hold an 18-bit descriptor pointer (low byte, middle byte, high two bits). Write bit 7 to $BFC F to start. Descriptor is 32 bytes: source address (3), destination address (3), vertex count (2), column-major signed Q8.8 3x3 matrix (18), translation XYZ (6). Status at $BFC0: bit 0 busy, bit 1 done, bit 2 error. Vertex records are little-endian XYZ words (6 bytes each). Descriptor is copied before bulk execution.

## Phase 5.2 perspective projector

Standalone `mgk_geometry_project` accepts camera-space signed Q8.8 XYZ, positive Q8.8 focal length and near plane, and signed Q8.8 screen-center offsets. It computes screenX = centerX + X*focal/Z and screenY = centerY + Y*focal/Z, preserving Z in the output. X and Y are returned as signed Q8.8 screen coordinates. Vertices at or behind the near plane, zero focal length, and quotient/output overflow set error. Division is iterative and independent of the CPU. The projector is currently a standalone tested block; bulk-pipeline and GDC-list integration remain subsequent work.

## Phase 5.2 bulk projection extension
Write $C0 plus descriptor high address bits to $BFCF for a 40-byte transform-and-project descriptor. Existing $80 command retains the 32-byte transform-only ABI. Append four little-endian words: focal length in integer pixels, near depth Q8.8, signed integer center X and Y. Output records retain six bytes: signed integer screen X/Y and Q8.8 Z. Near-plane equality is accepted; zero/negative depth and overflow abort the operation. This is not polygon clipping; use transform-only mode for geometry requiring clipping before projection. Inputs latched. CI pending.

REU status bits 1/2 are write-one-to-clear for both DMA and geometry; starting either command clears previous completion/error. Geometry does not request the CPU RAM bus. Extended descriptor DMA round-trip regression added; CI pending.

## Phase 5.3 near-plane clipper
Standalone mgk_geometry_clip takes packed camera-space convex polygons (3–16 XYZ Q8.8 vertices, first vertex in low bits) and positive Q8.8 near depth. Outputs up to 17 vertices, preserves winding, includes on-plane vertices without duplicating intersections at endpoints. Fully outside returns count zero successfully; fewer than three output vertices are degenerate and must be discarded downstream. Intersection arithmetic uses iterative division, truncating interpolation delta toward zero from the lower-depth endpoint. Nonconvex inputs unsupported. Result and count valid on done. Not yet connected to REU or projector. CI pending.

## Combined polygon pipeline
mgk_geometry_polygon accepts 3–16 packed object-space Q8.8 XYZ vertices, column-major matrix, translation, focal pixels, positive Q8.8 near depth and signed integer screen center. It transforms each vertex, clips the complete convex polygon, then projects surviving vertices. Returns 0 or 3–17 vertices (integer screen XY, Q8.8 depth); output atomic on success, previous output retained on error. Degenerate clipped counts below three discarded. Standalone only; REU descriptor and culling pending.

## REU polygon command
Write $A0 plus descriptor high bits to BFCF (bit5 selects polygon mode, takes precedence over bit6). Same 40-byte descriptor as projection; count is 3–16 convex polygon vertices. Source is buffered before processing. Destination must have 103 bytes available, containing one count byte followed by count six-byte projected XYZ records; unused tail unchanged. Zero count means fully clipped. Source/destination may overlap because input and descriptor are captured before writing. Poll BFC0 busy/done/error as before. No CPU RAM bus request during processing. CI pending.

## Optional backface culling
Polygon command $B0 enables culling (bit4); $A0 remains double-sided. After projection, a signed 40-bit shoelace sum is accumulated over all edges, including closing edge. Negative signed screen-space winding is visible (matches CUBEMAT); positive and zero area return count zero successfully. Uses quantized integer screen coordinates, so subpixel polygons may be discarded. No change to descriptor layout. CI pending.

## Viewport clipping (standalone)
mgk_viewport_clip accepts up to 17 projected vertices and clips convex polygons against four inclusive screen boundaries (X 0..255, Y 0..239). Up to 21 output vertices; fewer than three discarded. Integer screen XY and linearly interpolated Q8.8 depth (not perspective-correct depth). Iterative edge division; atomic output. Not yet integrated with REU. GDC polygons are limited to 16 vertices, so larger results require splitting. CI pending.

REU polygon bit3 enables viewport clipping ($A8/$B8). Destination reserve 127 bytes, count followed by up to 21 six-byte records. Existing commands unchanged. CI pending.

## GDC list output
$AC (double-sided) or $BC (culled) extends descriptor to 44 bytes: byte 40 color, bytes 41–43 little-endian VRAM surface base. Bit2 forces viewport clipping. Reserve 127 destination bytes. Output is opcode 5 polygon record(s) and FF terminator; zero vertices produces FF only. For 17–21 vertices, first record contains vertices 0–15, second contains 0,15..N-1. No clear command or automatic GDC start. CI pending; split and rasterizer integration not yet verified.

## Flat scene list generation
$EC double-sided or $FC culled: same 44-byte descriptor, source points to N fixed 98-byte records (byte0 vertex count 3..16, byte1 color, bytes2..97 packed XYZ), count field N=1..256, destination reserve 64*N+10 bytes. Source and destination ranges must not overlap. Descriptor color is background; matrix, translation and projection are shared camera parameters. Emits clear, faces in input order, FF. Invalid face may leave partial list; do not execute on error. Mesh data persists between submissions. No sorting, lighting or automatic rasterizer start yet. CI pending.

Scene depth sorting: EC/FC sort descending maximum original camera-space vertex depth; ties retain submission order. E4/F4 preserve submission order. Shared translation cancels in comparisons. This is a painter approximation, not per-pixel depth testing. O(N²) selection scan, up to 256 faces. CI pending.

Scene lighting: set descriptor byte43 bit7 (scene commands only); remaining seven bits retain surface address high byte. Face color selects aligned four-color palette ramp (color & FC), shade 0 ambient through 3 brightest. Hardware uses first three world vertices, cross product and max(0,-Nz)/(|Nx|+|Ny|+|Nz|), thresholds 1/4,1/2,3/4. Palette must be populated by application. Fixed world light toward -Z; camera motion does not move light. Degenerate first triple yields shade0. CI pending.

Object-local scene mode: byte43 bit6 enables 122-byte records, bytes98..115 column-major Q8.8 matrix, bytes116..121 XYZ Q8.8 translation. Object MAC transforms to world coordinates before sorting, lighting and camera pipeline. Bit7 lighting remains independent. Transform overflow fails scene. This is per-face placement, not indexed reusable mesh instances. CI pending.

Automatic rasterization: scene descriptor byte43 bit5 requests GDC start after successful list generation. REU busy remains asserted until rasterizer completes; status done/error reflects rasterizer outcome. CPU must not submit competing GDC jobs or DMA while scene runs. Automatic page flip not yet implemented. CI pending.

Automatic presentation: scene byte43 bit4 with bit5 enables scheduled flip to aligned surface page 0..2. Active page rejected; REU completion waits for actual VBlank flip. CPU must alternate back pages and avoid competing video jobs. CI pending.
