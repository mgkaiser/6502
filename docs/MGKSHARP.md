# MGK# language

**Parent project:** MGK-1  
**Status:** Design exploration, captured 2026-12-29. No implementation or validation claimed.

## Purpose

Build a C-like, hardware-aware structured assembly language for MGK-1. Favor readable, reentrant code and transparent generated assembly over full ISO C compatibility or aggressive optimization. A source-to-source translator/preprocessor emits ca65 assembly; ca65 and ld65 remain responsible for assembly, relocation and linking. This moves operand parsing, parameter bookkeeping, and frame construction out of increasingly complex ca65 macros.

## Language and ABI

- C-like functions, expressions, control flow, typed parameters, named locals, structures and pointers; preserve direct access to MGK-1 hardware and KERNAL services.
- Native inline ca65 assembly can reference named parameters and locals as direct/base-page operands, including indirect pointer addressing. Specify register/flag clobbers and width conventions when designing the ABI.
- Favor 16-bit parameters and native pointers. Support byte-sized data and 32-bit values. The compiler handles multiword argument order (high word pushed first, low word second for little-endian downward-growing stack), width, cleanup, and offset calculation.
- Use 65816-style stack frames: incoming parameters and locals share a relocatable direct/base-page working area, including local pointers usable with indirect addressing. This enables recursion and reentrancy without globally allocated temporary zero-page pointers.
- Assess the planned 65CE02 CPU option's base-page alignment and stack behavior against this requirement. Arbitrary unaligned 16-bit direct-page relocation is not assumed to exist on that CPU; decide whether the ABI uses aligned frames or an MGK-1 extension. Preserve existing CPU/firmware compatibility as appropriate.
- Emit readable assembly that can be inspected and debugged independently. Initial translator implementation language, exact grammar, type layout and ABI remain open; a small recursive-descent parser is a candidate.

## Native floating-point coprocessor integration (required)

MGK# must be aware of the [MGK-1 floating-point coprocessor](COPROCESSOR.md) and use it automatically for supported floating-point expressions on APU-equipped targets, not merely expose optional assembly wrappers.

- Define a native floating-point type (candidate spelling: `float`) using five-byte (40-bit) MBF, with exact MGK BASIC packing verified before implementation; specify storage size, alignment, literals, constant folding/rounding, float/integer conversions, mixed-type promotion, function arguments/returns and array/structure layout. Do not assume IEEE-754 or silently truncate integer values.
- Translate ordinary expressions such as `float y = (a + b) * c;` into the equivalent stack-oriented APU operations (FPPUSH/FPEXEC/FPPOP or MMIO/KERNAL equivalents). Keep intermediate values resident on the hardware stack rather than round-trip each operator through CPU RAM. Use APU comparisons for branches and documented integer/float conversions. Preserve expression evaluation semantics and side-effect order.
- Provide standard math functions/intrinsics (including sin, cos, sqrt, and others as commands become available), lowering to APU operations when supported; consider a combined sincos intrinsic with an explicitly defined two-result ABI. Functions not implemented in hardware use a documented runtime path.
- Allocate the APU's persistent scratch slots (F0–F15) for loop-invariant constants, frequently reused locals and temporary values when profitable. Use FPLD/FPST for direct CPU-memory transfers, FPMOV for slot copies, register-source FPPUSH/FPPOP, and optional direct register-operand operations if adopted. Track liveness, aliasing and volatile memory effects; spill/reload as needed, preserve values across calls under a defined caller/callee-save ABI, and integrate register-bank ownership with recursion, IRQs and stack management. FPCLR preserves scratch slots, but they must not be assumed initialized or owned across unrelated contexts.
- Compiler tracks expression stack depth and spills when needed; specify ownership, caller/callee preservation, recursion, nested calls, interrupt safety and error handling. Hardware stack is shared device state, not a replacement for relocatable CPU frames. Do not use FPCLR indiscriminately inside nested expressions or across owners. Ensure balanced stack on every normal/error/control-flow exit.
- Select enhanced opcodes when target CPU supports them and use the coprocessor's MMIO/KERNAL interface on the baseline CPU. Preserve readable ca65 output; implement opcode encoding support in translator/macros only after ISA audit. Non-APU targets may retain a documented software backend or report unsupported target capability explicitly.
- Synchronous behavior by default at language-observable boundaries; asynchronous scheduling is an optional optimization or explicit intrinsic, with dependency tracking and interlocks. Do not reorder side-effecting operations, volatile accesses or function calls.
- Test compiled mixed integer/float expressions, nested calls and recursion, conversions, branches, stack-depth/spill cases, errors, memory layouts, BASIC-compatible packing, and actual hardware use in generated ca65. Measure expression latency including transfers and compare with a reference backend.

## Far heap (REU-backed managed objects)

An optional runtime subsystem, deliberately independent of position-independent code.

### Ownership and initialization

- An explicit initialization call designates a bounded REU region as the far heap and configures **N cache buffers, each of M bytes**. M is the maximum supported object size; every resident object occupies one entire buffer slot. The buffer data footprint is exactly N × M bytes of conventional RAM, plus descriptors and allocator metadata.
- Example (illustrative syntax/addresses): `farheap_init(reu_base, reu_length, buffer_count, max_object_size)`.
- The configured region belongs exclusively to the far heap manager. Remaining REU space is available for explicit DMA and other purposes. Do not implement coherence with raw DMA into managed objects: accessing that region outside the far heap contract is unsupported.
- No automatic initialization, dynamically sized cache buffers, implicit buffer growth, or fallback into near RAM.
- Objects larger than M are rejected; use a collection of handles or explicit REU DMA instead. No object spans cache buffers; no partial-object paging or cache-line lookup.

### Handles and cache residency

- Far references represent managed REU objects, not ordinary CPU-addressable pointers. Initial goal: 24-bit far handles/address representation. The exact encoding (stable descriptor index versus backing address with associated metadata) is to be designed, including pointer aliases and offset semantics; do not assume a specific width for metadata or ABI slots yet.
- Each object's canonical descriptor knows its REU backing address, actual object size and cached-buffer index (or not-resident sentinel). Every alias must share the same residency state.
- Each buffer descriptor knows its current owning handle (or free sentinel), dirty state and whatever eviction/locking metadata is adopted. The two mappings must agree.
- On dereference: resolve descriptor, validate access, use the buffer directly if resident; on miss choose a free/evictable slot, write back the prior object on eviction if modified, mark prior object nonresident, DMA-read requested object from REU, and update both descriptors.
- Whole-object DMA transfers use actual allocation size. No writeback is required for a clean object. Writes update cached data; a dirty object is written back on eviction (explicit flushing is a possible API).
- A fixed contiguous buffer pool permits direct address calculation from buffer index; power-of-two sizes are an optional optimization, not a required restriction.
- Compiler-generated dereferencing hides initial cache resolution: e.g. `far Particle* p = far_malloc(sizeof(Particle)); p->x += p->vx;`. Exact syntax illustrative.
- Optional explicit lock/map and unlock API to expose a real 16-bit near pointer for a scoped lifetime, while pinning the slot; define dirty tracking for native assembly writes. No pointer may survive an eviction/release. Define behavior for nested dereferences, interrupts, and calls that can evict buffers before exposing transient addresses.
- Near heap remains distinct. Applications that do not initialize/use the far heap should not incur its RAM cost.

### Error contract

Reject calls before initialization and calls outside configured region/size/count constraints; validate region against actual REU capacity and pool against available CPU RAM. Define deterministic failure for out-of-memory, invalid/freed handles, out-of-bounds access and no evictable buffer. No silent fallback. Exact error codes, trap/return semantics, allocator and eviction policy remain design choices. Candidate API: init, allocate, free, optional resize/flush/available/map/unmap.

## Separate future workstream: position-independent code and overlays

Keep separate from far heap design and implementation; neither requires the other. Investigate relocatable data/context pointers, relative control flow/subroutine calls, fixed KERNAL interface, loader/overlay conventions, and potential CPU extensions only where needed. REU-resident executable images could be loaded to RAM as overlays. No commitment to an instruction-set change or scheduling at this stage.

## Suggested milestones

1. Specify syntax/types and calling convention, including little-endian multiword parameters, frame requirements, and baseline vs enhanced CPU target.
2. Implement a small translator emitting ca65 for functions, local variables, parameters, pointers, control flow and inline assembly. Assemble and run test programs; inspect emitted source.
3. Implement independent far-heap runtime using existing REU DMA with deterministic initialization, descriptor ownership, allocation, eviction, writeback and errors.
4. Add transparent far-object dereferencing to the translator and test aliasing, dirty eviction/reload, maximum-sized objects, invalid access, locked buffers if adopted, and repeated initialization policy.
5. Implement and validate native APU-backed floating-point types, expression lowering, intrinsics and call/stack ABI in coordination with the coprocessor workstream.
6. Evaluate position-independent code separately after defining its own ABI and loader requirements.

These are proposed design milestones, not a commitment to start implementation or modify hardware.

## Register-first allocation (design decision, 2027-01-01)

Prioritize explicit `register float` declarations, then allocate all eligible ordinary floats to F0–F15 (40 bits each) whenever possible. Prioritize explicit integer register declarations, then ordinary integers and pointers in zero page. Reserve sixteen contiguous 16-bit application pseudo-registers R0–R15 (32 bytes), independent of KERNAL parameter/scratch and interrupt workspace. KERNAL preserves both banks. Use liveness, alias analysis, call preservation and spills; address-taken values require coherent addressable storage. Warn if an explicit register preference cannot be honored. Additional zero-page allocation may reclaim BASIC workspace under standalone or save/restore execution profiles; BASIC-callable code must preserve live interpreter state. Use an authoritative firmware allocation map; exact addresses and ABI remain to be audited. Customize the cc65 target/runtime for DMA-backed bulk memory operations while preserving standard C synchronous semantics; expose asynchronous operations separately. Stock cc65 floating-point limitations require explicit FPU APIs or compiler extensions.
