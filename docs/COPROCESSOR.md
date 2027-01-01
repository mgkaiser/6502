# MGK-1 floating-point coprocessor (APU)

**Status: proposed subproject, design only (2026-12-31).** No RTL, opcode assignments, register allocation, firmware changes, synthesis results or performance claims are implied. [ROADMAP.md](ROADMAP.md) remains the project-level source of truth.

## Goals and architectural precedent

Borrow the 8231A/Am9511 peripheral's stack-oriented command interface and the 8087's independently executing coprocessor model, not their exact binary formats, opcodes or microcoded arithmetic engines. The 8231A supports integer and floating-point arithmetic, trig and other transcendental functions; its float multiply takes 146–168 clocks and sine 4,464 clocks. A modern FPGA can use wider arithmetic, DSP slices, BRAM and parallelism instead. Actual latency, resource cost and achievable clock rates must be measured, not inferred from these historical numbers.

Accelerate MGK BASIC and assembly/MGK# applications without putting floating-point execution state in the CPU's architectural registers. Preserve existing MPU/KERNAL integer and Q8.8 APIs (including MATH_EXEC at $F02A and MATH_TRIG at $F02D) and existing program compatibility. No replacement of the GDC/geometry accelerator is implied.

## Number formats and stack

- Use five-byte (40-bit) native Microsoft Binary Format (MBF) as the architectural storage target, subject to compatibility verification with the actual MGK BASIC build: first verify whether it uses four-byte or five-byte packed floats, its FAC representation, exponent encoding, byte order, rounding, zero, underflow/overflow and error semantics. Five-byte MBF has 8 exponent bits, 1 sign bit, 31 stored fraction bits and an implicit leading bit (32-bit significand); four-byte MBF has 24-bit significand precision. The 8231's own 32-bit float is not MBF.
- Native operand stack: 16 entries, each 40 bits (80 bytes total for packed five-byte operands), with a five-bit depth counter. Unpacked working operands may be wider. Specify integer/fixed/float interpretation per operation, including stack representation and width/conversion semantics; decide if explicit type tags are useful. Do not silently reinterpret incompatible formats.
- Stack is LIFO; binary commands consume rhs then lhs and push lhs op rhs. Unary commands replace TOS. DUP, SWAP and DROP manage intermediate results. Detect overflow, underflow, malformed operands and insufficient output capacity before execution; never silently overwrite older entries. Define atomic failure behavior, sticky error reporting and whether a failed operation leaves stack unchanged (preferred).
- Internal arithmetic candidate: 32-bit significand, 32x32 multiply with 64-bit product, wide intermediate add/subtract, iterative divider, leading-zero detector/barrel shifter, guard/round/sticky bits. Handle exponent range, zero, signs, normalization, cancellation and rounding; no IEEE-754 compatibility requirement unless explicitly added later.

## Persistent APU scratch-register bank

In addition to the operand stack, provide N indexed, independently addressable numeric scratch slots (N=16, F0–F15, 40 bits per slot; 80 bytes of raw storage, excluding tags/validity and control). This is separate from the 16-entry operand stack. Register selectors fit in four bits for the proposed initial bank; determine exact opcode encoding and capability reporting during ISA/API audit. Data format/width rules follow the stack and native MBF contract.

| Instruction | Proposed operation | Illustrative host CPU cycles |
|---|---|---:|
| FPLD Fn, addr | Load packed value from CPU memory directly into slot; bypass stack | 10–13 |
| FPST Fn, addr | Store slot directly to CPU memory; preserve slot and stack | 10–13 |
| FPPUSH Fn | Copy slot to stack; preserve slot | 3–4 |
| FPPOP Fn | Pop stack into slot | 3–4 |
| FPMOV Fd, Fs | Recommended slot-to-slot copy without stack; packed pair of four-bit selectors possible | 3–4 |
| FPEXEC #cmd, Fn | Optional register-operand arithmetic form: replace TOS with TOS op Fn, preserving slot; no separate push | TBD |

Cycles are architectural estimates for an extended opcode and a byte-wide CPU bus with five-byte operands, no memory waits/contended transactions and APU ready. Not measured. Register-to-register and register/stack transfers can use the internal full-width datapath without CPU RAM traffic; FPLD/FPST retain ordinary multi-byte CPU addressing and transfer overhead. Optional register-operand arithmetic must preserve documented ordering for noncommutative operations and have explicit command/stack effects, error and synchronization semantics.

Example, with Y, X and 40 resident in F0, F1, F2:
```asm
        FPLD F0, Y
        FPLD F1, X
        FPLD F2, CONST40

        FPPUSH F0
        FPPUSH F2
        FPEXEC #FP_MUL
        FPPUSH F1
        FPEXEC #FP_ADD
        FPPOP F3
        FPST F3, RESULT
```
Arithmetic portion (FPPUSH through FPPOP) is roughly 24–28 host CPU cycles under preliminary latency assumptions; setup and final memory store are additional. Using already-resident variables/constants avoids repeated memory transfers; compare against direct memory operand paths and measure before fixing timing specifications.

- Slots persist across operations and FPCLR. FPCLR remains a stack/error reset, not a register-bank reset; FPDEPTH counts stack entries only. FPSTATUS/FPDEPTH return read-only, nonblocking 8-bit results in CPU A with N/Z updated as for LDA, other flags/registers unchanged; exact status bits remain to be assigned. Define slot initialization/validity at cold reset and FPABORT/recovery; never assume slots hold valid constants after reset. FPABORT should invalidate pending writes and must not silently corrupt other owners' slots.
- Support busy interlocks/serialization for slot accesses touching in-flight operations; initially serialize all APU accesses that modify/read operand or slot state (status/depth remain nonblocking). Define atomic load/pop/move writes and behavior on memory transfer faults, invalid selector and uninitialized slot; no silent data loss.
- Extend the ordinary MMIO/KERNAL path with indexed slot selection and direct transfer semantics (address/command/data mapping not yet assigned). Keep host-CPU and MMIO behavior equivalent. Register owner, caller/callee-save conventions, recursion/spill policy and interrupt/context save/restore must cover both stack and slots. Constants may be pinned or reserved only under an explicit ownership/ABI agreement; do not reserve permanent slots before studying compiler/BASIC needs.
- Test persistence through FPCLR, slot/stack copying and depth invariants, FPLD/FPST memory byte order and boundary/fault behavior, register-to-register move, optional direct operand arithmetic, busy/async and reset/interrupt/ownership races. Measure transfer savings, actual instruction timing, register-file resource cost and native-emulator parity.

## Proposed CPU interface (mnemonics, not assigned opcodes)

| Instruction | Proposed effect |
|---|---|
| FPPUSH addr | Read packed operand from CPU memory and push on APU stack |
| FPPOP addr | Pop result into CPU memory; wait for in-flight operation first |
| FPEXEC #cmd | Submit operation, optionally wait (see synchronization decision below) |
| FPEXECASYNC #cmd | Submit operation and resume CPU when accepted, not when complete |
| FPWAIT | Wait for APU idle/completion |
| FPCLR | Wait for active operation to finish, logically empty stack and clear arithmetic/status errors; preserve scratch registers and configuration |
| FPABORT | Optional separate cancellation/reset of current APU operation/stack |
| FPSTATUS | Read busy/done/error and comparison/condition state |
| FPDEPTH | Report stack depth |

Example:
```asm
        FPCLR
        FPPUSH A
        FPPUSH B
        FPEXEC #FP_ADD
        FPPUSH C
        FPEXEC #FP_MUL
        FPPOP RESULT
```

- Open decision: FPEXEC could be synchronous with a distinct FPEXECASYNC opcode, or asynchronous by default (8087-like) with FPWAIT providing explicit synchronization; prefer the simpler encoding when the semantics are settled. Commands touching busy stack must serialize/interlock, wait, or return a documented busy error; no undocumented races. One in-flight operation initially; queued commands are not required.
- Command is an immediate byte in examples; a separately staged/pushed command then EXEC is another possible encoding. Keep command and operand channels logically distinct so an operation code is never accidentally treated as data.
- Direct/absolute and zero-page indirect addressing are candidates, compatible with MGK# direct/base-page frames. Document packed byte order, addressing, page crossings, illegal destinations, bank boundaries, MMIO side effects and multi-byte interrupt/fault behavior. Audit opcode space against both current 6502 and planned 65CE02; use an escape/prefix if appropriate. No opcode values assigned yet; keep vanilla CPU personality and firmware compatibility.
- For CPU-to-APU RTL linkage, evaluate command/data ready-valid handshake, busy/done/error, and byte transfers. CPU performs memory addressing and transfer, no APU bus mastering required for initial scalar implementation. A conventional memory-mapped data/command/status interface (and KERNAL wrappers) should remain available to ordinary 6502 code. Select unused register space only after auditing $BF00 page, especially existing MPU at $BFB0 and IRQ/video allocations. Preserve IRQ/NMI, REU arbitration, 1/2/4/8 MHz CPU enables and current timing contracts.
- Busy/completion can be polled or optionally signal IRQ via existing controller. FPWAIT must not deadlock or prevent RESTORE/recovery; define interrupt acceptance and non-reentrancy/ownership. ISR and foreground must not share a stack without a lock/save/restore protocol. If interrupts use APU later, document context save/restore. FPCLR cannot cancel a running operation unless explicitly defined; FPABORT is separate and must suppress stale late completions and define behavior during transfers. Reset/recovery must leave an empty stack and known flags.
- FPCLR is logically cheap (depth reset, no need to overwrite physical stack storage); it is particularly suitable for BASIC error recovery. Verify BASIC hooks do not accidentally clear an active independent owner's context.

## Command families

Initial: ADD, SUB, MUL, DIV, compare (document flags/status, stack effect), integer/float conversions (signed and unsigned 16/32-bit where useful), DUP/SWAP/DROP, constants ZERO/ONE/PI. Consider NEG/ABS, FIX/TRUNC, rounding and fixed-point operations.

Next: SQRT, SIN, COS, combined SINCOS (one argument, two results; explicitly define push order, e.g. sin then cos), TAN, inverse trig, EXP, LN/LOG10 and POW; MOD and other functions as justified by BASIC/MGK# use. TAN singularities, inverse-trig domains, log of nonpositive numbers, negative square roots and overflow require explicit errors or BASIC-compatible behavior. Commands beyond the initial subset are design candidates, not implemented features.

## Trigonometric table and interpolation: options and limitations

Use one quarter-wave sine table over [0, pi/2] inclusive. Reduce phase, determine quadrant, mirror table index/fraction and apply sign; cosine is sine at a quarter-turn offset. SINCOS shares argument reduction and quadrant decode (two sample pairs may still require multiple BRAM reads). Candidate internal representation: unsigned fixed-point samples able to represent exactly 0 and 1 (e.g. unsigned Q1.31), plus widened signed differences/products and sufficient guard bits. Convert magnitude/sign back to native MBF at the end. Do not use signed Q1.31 for the positive endpoint without an explicit correction.

For N equal intervals, store N+1 32-bit samples, including both endpoints. Linear interpolation is y = y0 + f*(y1-y0), where f is the fractional table position. Ideal absolute error bound for sine/cosine is h^2/8, h=(pi/2)/N radians (from max absolute second derivative <=1):

| Intervals N | Raw bytes, 32-bit samples | Ideal maximum absolute error |
|---:|---:|---:|
| 256 | 1028 | 4.71e-6 |
| 512 | 2052 | 1.18e-6 |
| 1024 | 4100 | 2.94e-7 |
| 2048 | 8196 | 7.35e-8 |

These are analytical bounds, not measured accuracy. They exclude quantized input/phase reduction, table coefficients, fractional index truncation, fixed-point arithmetic and result rounding. Actual BRAM usage depends on physical block granularity, width and port count. Endpoint-inclusive tables require an additional sample; handle the exact last index without reading past it. Single- or dual-port BRAM may require serialized fetches, especially for cubic interpolation or SINCOS.

Key limitation: even a 2,048-interval linear table does not deliver the full effective 32-bit mantissa precision of five-byte MBF near magnitude one. Merely converting its output to MBF does not restore lost digits. For full-range absolute error near 2^-32, a uniform linear table would require roughly 36,400 intervals (over 140 KiB at four bytes/sample) even before other error sources. Relative error and ulp error can be much worse near zero; a uniform absolute error target does not guarantee correctly rounded MBF outputs. Very small nonzero inputs may disappear in a fixed-width phase or output format; consider a small-angle path and sufficiently wide intermediates.

Evaluate quadratic/cubic interpolation with a smaller table, derivative-assisted interpolation, CORDIC or suitable polynomial approximation as alternatives. Higher interpolation order can reduce approximation error but adds data reads, arithmetic, coefficient precision/boundary handling and latency; do not promise correct rounding or BASIC-identical results without testing. Compare monotonicity, symmetry, continuity, numerical accuracy, cycle count, BRAM/DSP/LUT usage and FPGA Fmax.

Radians are the BASIC-facing input. Accurate argument reduction modulo 2*pi is essential; large MBF angles require extended-precision reduction constants and intermediates or a documented supported precision/range limit. Simple division/modulo using one rounded constant can severely misreduce large angles. Negative angles, quadrant boundaries and phase wrap must behave consistently; ensure exact axis values for exact binary-phase inputs and define expected behavior for rounded radian constants. Support an optional native binary-angle mode for graphics, using convenient fixed-width phase and wraparound, while preserving existing MPU's phase-byte/Q8.8 contract. Do not implicitly interpret radians as binary phase. Consider separate fast graphics vs higher-accuracy BASIC paths if accuracy goals differ.

Share trig LUT/datapath with existing fixed-point MPU/GDC geometry only if beneficial; explicitly arbitrate any contention, bound service latency, preserve existing Q8.8 behavior and renderer deadlines, and benchmark concurrent workloads. Keeping separate resources may be preferable to harming frame pacing.

References: Intel 8231A datasheet (https://paulplatt.com/wp-content/uploads/2011/08/8231a.pdf); Intel ASM86 Language Reference Manual (https://www.bitsavers.org/pdf/intel/ISIS_II/121703-003_ASM86_Language_Reference_Manual_Nov83.pdf) for 8087 synchronization background; Commodore BASIC 4 reference manual (https://www.commodore.ca/wp-content/uploads/2018/11/Commodore_Basic_4_Users_Reference-Manual-1.pdf) for five-byte packed BASIC format. These are architectural precedents; existing MGK source is authoritative for its own ABI.

## Required language integration: MGK BASIC and MGK#

Both languages must automatically use the APU for supported mathematical operations on APU-equipped targets. Hardware integration is a subproject deliverable, not merely a demonstration or optional user-facing library.

### MGK BASIC

- Replace or dispatch from existing floating-point arithmetic and math-function entry points (FAC/ARG, arithmetic, comparisons and conversions) to APU drivers; ordinary BASIC expressions, numeric comparisons and existing functions such as SIN/COS/SQR must transparently use the hardware as commands become available. No new BASIC keywords, explicit POKEs or application changes required for acceleration.
- Preserve the actual packed numeric representation, interpreter calling conventions, evaluation order, rounding and established error/domain behavior. Audit software-visible results versus original routines; agree on any approximation/rounding differences before adoption. Unimplemented functions and targets without APU use a documented software path; retain selectable software baseline for regression/rollback.
- Start with per-operation compatibility, then evaluate retaining intermediate expression operands on APU stack and frequently used temporary values/constants in scratch slots to avoid FAC/ARG round trips; ensure BASIC variable writes/aliases and any shared ownership cannot leave stale cached values. Ensure interpreter evaluation stack, nested functions, interrupts and error recovery remain correct. Clear only the owned APU context on aborted expression/READY recovery.
- Confirm through traces/counters that ordinary BASIC arithmetic and trig actually exercise hardware; run existing numeric and graphics regressions on both backends and benchmark end-to-end including byte transfer, tokenization/interpreter overhead and wait states.

### MGK#

- Native floating-point type and expressions lower automatically to APU stack operations, with hardware-backed math intrinsics, conversions and comparisons. Keep intermediate results on the hardware stack when legal; allocate persistent scratch slots for constants and profitable long-lived values, use direct FPLD/FPST/FPMOV and register FPPUSH/FPPOP, spill for excessive expression depth, register pressure or call boundaries. Support both extended CPU instruction and MMIO/KERNAL code-generation backends according to target CPU.
- Define float type packing and mixed-type conversions, calling convention, balanced stack effects, ownership, nested calls/recursion, interrupts, error propagation and asynchronous synchronization. Native MBF compatibility with MGK BASIC is preferred where practical; confirm exact representation. Keep explicit assembly access also.
- See [MGK# language design](MGKSHARP.md) for compiler/type/ABI requirements. Validate actual generated assembly uses APU; language-level source tests cover nested expressions, comparisons, intrinsics, spills, calls, errors and output precision.

## Suggested milestones and validation gates

1. Audit actual BASIC number/FAC format and rounding/error handling; review current CPU and 65CE02 opcode space, MMIO and KERNAL MPU ownership. Choose command encoding, synchronization, stack effects, exact status/error and interrupt/recovery contracts.
2. Build independent high-precision reference model, golden vectors and stack/handshake tests. Implement scalar arithmetic and stack in standalone RTL; confirm exact supported conversions/rounding, overflow, underflow, division by zero and comparison. Measure DSP/BRAM/LUT and synthesis timing on selected FPGA, guest CPU cycles and simulator cost.
3. Integrate MMIO/KERNAL and optional enhanced CPU instructions; preserve baseline and clock modes. Test blocking/nonblocking operation, back-to-back submission, scratch-slot transfers/persistence/ownership, transfer/page-boundary faults, stack overflow/underflow, FPCLR/FPABORT, reset/NMI/IRQ, busy isolation, arbitration and native emulator parity. No new opcode exposure until audit passes.
4. Prototype trig independently: generate reproducible table offline from high-precision source; test all quadrants, negative/large/tiny angles, endpoints, wrap, extrema, discontinuities, zero and near-zero, random/dense sweeps. Record absolute, relative and ulp error vs high-precision reference, compare BASIC software outputs and characterize worst cases; include complete reduction and conversion error. Compare linear/quadratic/cubic table approaches and alternative engines; decide accuracy threshold before committing table size/format. Validate SINCOS order and resource contention.
5. Implement automatic hardware-backed arithmetic and math functions in MGK BASIC and native floating-point expressions/intrinsics in MGK# (required language integration above). Preserve BASIC packed storage and FAC/ARG/error conventions; implement compiler stack/call/target ABI. Compare both against software/reference baselines, existing BASIC/geometry demos and arithmetic regressions. Measure end-to-end speed including operand transfers, waiting, error handling and ROM footprint; verify hardware invocation rather than silent software-only execution.
6. Evaluate reuse with existing MPU/geometry only after standalone correctness and measured performance; verify GDC/VRAM/REU and scheduled video cadence, with rollback to current MPU/firmware. Update ROADMAP checkpoint only when code/build/runtime validation actually occurs.

## Application register architecture (design decision, 2027-01-01)

MGK6502 is the proposed extended CPU name. F0–F15 are sixteen 40-bit application floating-point registers (80 bytes), distinct from the 16-entry 40-bit operand stack (80 bytes). Internal arithmetic may be wider. R0–R15 are reserved names for sixteen 16-bit memory-resident integer registers in 32 contiguous zero-page bytes, separate from KERNAL parameter and scratch space. KERNAL must preserve both application banks. Exact zero-page addresses and ABI require audit; no implementation implied. MGK# prioritizes explicit register declarations, then allocates ordinary floats to F registers and integers to zero page whenever possible, spilling only as necessary.

```mermaid
flowchart TD
 CPU[MGK6502] <-->|8-bit operand transfers / commands| FPU[APU]
 FPU <-->|40-bit| F[16 F registers / 80 bytes]
 FPU <-->|40-bit| S[16 stack entries / 80 bytes]
 FPU <--> A[32-bit significand / 64-bit multiply product]
 CPU <-->|16-bit address / 8-bit data| BUS[System bus]
 BUS <--> RAM[Main RAM / 48 KiB]
 RAM --- R[Zero page R0-R15 / 32 bytes]
 BUS <--> ROM[Banked ROM / 128 KiB]
 BUS <--> DMA[DMA / REU]
 BUS <--> GDC[GDC / blitter / affine]
 DMA <-->|24-bit address| REU[Extended RAM]
 DMA <--> GDC
 GDC <-->|18-bit address| VRAM[256 KiB VRAM]
 GDC --> HDMI[HDMI]
```

Logical proposed architecture; physical REU/VRAM data transfer widths require RTL audit. CPU memory transfers remain byte-wide.
