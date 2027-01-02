# Development roadmap

## Current milestone — continued internal development

**Owner decision (2027-01-01): the community preview is deferred.** MGK-1's
tested emulator, native Verilator and board-facing FPGA firmware workloads
are now functionally qualified in simulation, but the project is not yet
ready for a public preview. Continue internal development and qualification
on the coherent main branch. Do not publish preview artifacts, create a
preview tag, change repository visibility, solicit external feedback,
or commit to hardware on the basis of this checkpoint. Select the next
development feature with the owner rather than assuming a release freeze or
a release schedule.

The [deferred preview checklist](RELEASE_PREVIEW.md) is retained for when
the owner explicitly resumes that milestone. The compact
[project state](PROJECT_STATE.md) is the starting point for new sessions;
this roadmap preserves detailed development history and future designs.


## Backlog — optional per-sprite right-edge clipping (2027-01-01)

Owner-approved backlog item only; implementation deferred. Allocate sprite descriptor byte 5 bit 7 ($80) to optional right-edge clipping. When set, suppress that sprite's pixels at screen X=248–255, leaving X=0–247 available; when clear, preserve current behavior. Keep eight-bit unsigned X/Y coordinates, existing wraparound, and full-width background/character/bitmap rendering. No global border or coordinate bias. Sprites positioned at X=248–255 are fully hidden, including expanded sprites. Apply clipping before sprite priority composition; explicitly define collision behavior before implementation. Maintain emulator, native RTL and FPGA parity, document the flag and BASIC access, and test boundaries, expansion, priority and mixed clipped/unclipped sprites. No implementation or preview release authorized by this entry.

## BASIC affine access (2027-01-01)

First-class affine texture operations: AFFSRC, AFFDST, AFFMAT and AFFBLIT
(tokens $E8–$EB), preserving existing synchronous BLIT syntax. Uses existing
GDC list opcode $07, caller-owned 54-byte REU scratch and a private page-2
record. Ordinary BASIC numbers convert to signed Q16.16 without manual POKEs.
See [BASIC reference](BASIC.md#affine-texture-blits) and
[coverage backlog](BASIC_EXTENSIONS_PLAN.md). Native/board firmware parity
must be requalified; no RTL changes or public preview.

## Planned — banked BASIC extensions (2027-01-01)

Owner-approved roadmap item; architecture/refactoring milestone, not an
implemented ROM-map change. Complete before the next substantial batch of
[BASIC hardware coverage](BASIC_EXTENSIONS_PLAN.md), so the interpreter and
fixed KERNAL do not become the limiting factor.

The affine BASIC build uses 7,747/8,192 bytes in bank 1 (445 free) and
3,015/3,792 bytes in the fixed BASIC extension region (777 free).
Existing banks 6–14 provide 72 KiB of reserved firmware capacity, without
changing ROM size, the CPU memory map, or the bank-select register.

Proposed logical allocation (subject to linker sizing and review):

| ROM bank | Planned role |
|---|---|
| 0 | Existing boot and font, unchanged |
| 1 | BASIC core: tokenizer, parser, evaluator, runtime and dispatch integration |
| 2 | Existing SD/FAT16 driver, unchanged |
| 3–5 | Existing diagnostics/demo payload, unchanged |
| 6 | BASIC graphics: bitmap/tile/palette, blitter, affine |
| 7 | BASIC sprites, animation and collisions |
| 8 | BASIC hardware math and future FPU integration |
| 9 | BASIC geometry/3D and presentation |
| 10–14 | Unallocated expansion capacity |
| Fixed $E000–$FFFF | Existing KERNAL/vectors and compact, always-visible BASIC dispatch/call gates |

- Define and document a private banked extension ABI: stable token-to-bank
  and entry dispatch, fixed-ROM call/return gates, bank-1 parser/evaluator
  callbacks, register/flag and FAC/workspace ownership, nested call limits,
  and interrupt-safe bank restoration. Audit the existing K_BANKCALL
  trampoline and SD bank calls; preserve public KERNAL addresses and behavior.
  All ROM bank switching must execute from fixed ROM or unbanked RAM.
- Handle BASIC errors, STOP/break, warm restart and other nonlocal exits
  explicitly: restore bank 1 and unwind the bank-call state before returning
  to the interpreter; no stale bank or stack frame. IRQ/NMI handlers must
  remain safe even during a bank switch; do not invoke BASIC from an ISR.
- Keep existing BASIC source and saved tokenized programs compatible. Move
  handlers incrementally (graphics first), retaining fixed-ROM code only
  where necessary. Audit token exhaustion separately; bank capacity alone
  does not solve it. Do not allocate new tokens or alter the public ABI
  in this planning milestone.
- Extend the ROM builder/linker to report used/free bytes per physical bank
  and fixed region, enforce capacities, and regenerate a common ROM artifact
  for all engines. Keep the generated ROM map and canonical references current.
- Acceptance: clean reproducible ROM build; all existing BASIC tests and
  native/KERNAL/disk paths unchanged; targeted cross-bank/nested calls,
  parser callbacks, errors and recovery, interrupts, register/flag/FAC
  preservation and tokenized LOAD/LIST/RUN. Requalify C++ emulator, native
  Verilator and FPGA guest differential tests before integrating the refactor.

## Active development — native functional emulator (2026-12-31)

**Owner priority — comprehensive BASIC access:** [hardware coverage plan](BASIC_EXTENSIONS_PLAN.md). Existing hardware and future affine stages get first-class BASIC wrappers; POKE-only access does not complete a feature.

**BASIC language contract:** [BASIC language and extension reference](BASIC.md). Maintain the syntax, examples, token ABI and validation status alongside firmware changes. The BASIC documentation gate checks the locked tokens, every extension syntax entry and audited interpreter/console/SD source fingerprints.

**Canonical specification:** [Programmer's reference](PROGRAMMERS_REFERENCE.md). Keep addresses, memory ownership, KERNAL ABI and feature parity current in the same commit as guest-visible changes. The emulator regression checks reference coverage, committed ROM anchors and audited source fingerprints.

- **macOS RTL portability (2027-01-01):** user-provided Icarus 13.0 log at d0ef5e5 passed ROM banking, IRQ and timers, then failed elaborating REU due to declarations after use (Icarus also segfaulted). Reorder forward-referenced declarations in REU, math, native/FPGA video and both tops, plus geometry bulk testbench; no RTL behavior or API change intended. Add macOS RTL CI using Homebrew Icarus/Verilator and the existing `native/rtl-test.sh` gate. The user subsequently passed all 19 testbenches on macOS Icarus 13.0/Verilator 5.054; both OS CI jobs passed before board-facing BASIC/SD integration.

**Priority pivot:** the independent C++ emulator is now the primary application-development target, alongside the Verilator reference simulator and eventual FPGA. Further Verilator performance tuning is backlog; no change to the underlying FPGA architecture is required merely to accelerate host simulation. FPGA synthesis, board bring-up and formal timing closure remain outstanding.

- Emulator in [emulator/](../emulator/README.md), based on RTL graphics checkpoint 094ca9a: current ROM, CPU/memory, backgrounds, keyboard, IRQs/timers, SPI SDHC and asynchronous blitter. Console scroll now works. Existing TESTS/ALL.BAS loaded through the actual FAT16 firmware reports PASS 17 / FAIL 0; BASIC disk create/save/load/delete and persistent-image reopen pass. GRAPHICS/CAMERA.PRG BLOAD verified at this initial checkpoint (execution is validated below).
- Default interactive executable is windowed SDL (software rendering; X11 forwarding errors are explicit); SDL dummy frame presentation and BASIC typing tested; user confirmed real XQuartz text and modes 1/2 output. Interactive emulator and updated native Verilator SDL simulator use one raw `build/sdcard.img` with exclusive writer lock and atomic replacement; bounded/scripted/headless/PGO workloads remain volatile unless explicitly given a path. Shared file adapter/lock round-trip passed with a synthetic RTL storage array, and both native harnesses passed interface syntax checks. Actual Verilator build and cross-engine regression (`bash native/shared-sd-test.sh`) remain pending on the host.
- Interactive emulator status bar reports selected CPU MHz, percentage of real-time clock pacing, effective MHz and new guest FPS every half-second. Host-only; no changes to guest VRAM, raster, firmware or performance benchmark path. Rate/overlay unit tests and SDL dummy presentation pass at 8 MHz (100%, 97.9 FPS), 4 MHz (100%, 97.8 FPS) and uncapped (>100%). User observed the live status bar over XQuartz at 16% speed and 16 FPS, exposing an 80K-cycle per-render pacing cap. SDL loop now catches up to wall-clock deadlines (bounded virtual/host slices), with frame skipping instead of CPU slowdown. A dummy 62 ms display delay test gives 100% CPU pacing at 14.8 FPS; User subsequently confirmed the emulator is up to speed; exact host/backend rates for that confirmation were not supplied.
- Bitmap mode fix: user reported mode 0 black with tile/text working. Direct PLOT was verified; LINE was trapped waiting on the unimplemented GDC status register. Direct GDC line/rectangle/fill/clear now implemented with busy/done/error, source 4 IRQ, clipping and CPU/blitter arbitration. Tests render the original GRAPHICS/GDC.BAS (20,650 nonblack pixels) and return to text on key; real window bitmap acceptance pending. REU-based command lists were deferred at this checkpoint and are implemented below.
- Sprite compositor and collisions: all 64 descriptors, 1/2bpp, X/Y expansion and flips, clipping, priority, behind-foreground in all background modes, sticky $BF1D–$BF24 flags and $BF25/source 7 level IRQ. Collision groups advance at four-clock raster boundaries even headless; displayed pixels use a current VRAM snapshot. Unit tests exercise all slots, transparency, palette index zero, clear/ack and blitter descriptor writes; original GRAPHICS/SPACE.BAS animates/moves four sprites to x=240 and exits on key. SDL dummy workload matches the headless final framebuffer byte-for-byte; 100% 8 MHz pacing and 99.8 FPS on the regression host. Full regression passed, including BASIC 17/17 and 62 ms slow-display pacing (100%, 15.1 FPS). No RTL or firmware changes. Detailed RTL timing comparison and real-window sprite acceptance pending.
- REU/VRAM DMA implemented: separate 256 KiB expansion RAM, $BFC0–$BFCF DMA register contract, all five operations, range checks, 64 KiB transfer length, idle W1C, IRQ3, retained memory on reset, RAM-DMA CPU stalls and asynchronous fill/video DMA. Two master-clock phases per byte without contention; CPU > REU VRAM phase > blitter > GDC. Unit tests cover bounds, CPU speed/stalls, timers, DMA to sprite flags, priority, IRQ and invalid geometry start. Published TESTS/REU.BAS passes 10/10, KERNAL START/WAIT/STATUS/SIZE and VRAM round trip pass, original GRAPHICS/DMASHOW.BAS verifies four distinct 60 KiB pages byte-for-byte plus key exit and palette restoration. SDL dummy slideshow matches the headless framebuffer byte-for-byte (59,648 nonblack pixels, 17 colors); maintains 100% CPU pacing at 97.8 FPS. Full GCC build/regression passed without warnings; User supplied Mac Apple Clang 21 regression log for f49b44d: BASIC 17/17, REU 10/10, no test compiler warnings, sprite/REU SDL 100% pacing at 99.9/98.0 FPS and headless BASIC/sprites/REU 374.5/238.4/291.9M master cycles/sec. Real-window acceptance is distinct. SPACE.BAS actual two glyph patterns and all sprite pixels verified; user screenshot is consistent with its intentionally generated pattern. Fixed the reported Clang misleading-indentation warning by restructuring the immediate addressing case without changing semantics; useful diagnostics remain enabled. No RTL/firmware changes.
- GDC REU lists and polygons: all existing record types, byte-budget and bounds validation, two-clock fetch handshake with DMA backpressure, one IRQ per completion, closed outline edges and half-open even-odd polygon scan/step timing. Shared RTL regression shapes, independent exact-rational oracle (negative slopes, self-intersections, clipped and 16-vertex cases), byte-budget, invalid opcode/count/base and arbitration tests pass. Original TESTS/LIST.BAS passes 5/5; published KERNAL GDC SUBMIT/WAIT/STATUS passes; GRAPHICS/GDCLIST.BAS renders the rectangle and triangle and returns on a key. SDL dummy matches headless framebuffer byte-for-byte (43,200 nonblack pixels, 15,548 triangle pixels), 100% 8 MHz pacing at 99.8 FPS. Full GCC and SDL regression passes, no compiler warnings, prior BASIC 17/17 and REU 10/10 retained. Shared production RTL and firmware unchanged.
- FPGA parity explicitly tracked: existing physical-top video backend uses fixed maps/legacy base, lacks extended scroll/split, blitter, collision IRQ, sprite flip/foreground priority and keyboard. Shared GDC/REU/maths modules are already connected; do not conflate native Verilator and FPGA-top validation. Added separate `bash native/rtl-test.sh` (same build/results.txt, no SD writes), clocked board-top smoke, FPGA-specific video/REU/GDC test and RTL CI steps. Fingerprint the FPGA top/video/VRAM/raster sources in the programmer reference. Icarus/Verilator unavailable on this host; new board-facing simulation tests await CI/host validation. User confirms improved native simulator performance on Mac. FPGA feature closure, synthesis and board timing are tracked separately; keep parity with shared RTL and do not remove FPGA capabilities.
- Math MPU implemented: all eight RTL commands on $BFB0–BF, exact quarter-wave table, 32 master-clock division and atomic result/remainder, busy writes ignored, divide-by-zero/overflow behavior. Unit tests cover all 256 phases, signed and wide boundaries, reset, error clearing, CPU speed and DMA independence. Existing GRAPHICS/MATHHW.BAS 6/6, DIVHW.BAS 5/5 and published K_MATH_EXEC/K_MATH_TRIG pass. Unmodified GRAPHICS/GEOTEST.PRG passes all eight CPU-side geometry stages, MATHBEN.PRG reports all three timings, CUBELIVE.PRG renders a changing 3D cube and Escape returns to BASIC. Launch via emulator/cube-workload.txt; does not require the autonomous REU geometry accelerator. Full GCC/SDL-dummy regression passed without compiler warnings, CUBELIVE 2,401 nonblack pixels and byte-identical headless/SDL frame, 100% CPU pacing and 87.8 host FPS, BASIC 17/17, list 5/5 and REU 10/10. Results at build/results.txt. No production FPGA/RTL/ROM changes; previous RTL CI math test passed. Prior RTL CI stopped at geometry_tb elaboration because a diagnostic referenced moved internal MAC signals; now prints public inputs/status instead, leaving the test cases unchanged. Subsequent RTL CI on b3e2c29 succeeded, including both FPGA-facing simulations.
- Autonomous REU geometry implemented in the emulator: all canonical transform/project, convex clipping/cull, viewport/list/split, scene sort/lighting/object, automatic render and scheduled flip commands. Checked Q8.8 MAC and integer projection, lower-end interpolation, stable max-depth painter sort, scene bounds, partial-output error behavior, REU/DMA/GDC contention and status ownership, IRQ isolation, active-page rejection. Host computations publish at master-clock chunk deadlines; exact subcycle timing and partial bytes on reset still need differential qualification. Original GRAPHICS/CAMERA.PRG runs; all keyboard pause/zoom/reset/Escape tests pass, 99 complete page flips over 2 virtual seconds (49.5 scene FPS; emulator master clock 8MHz); nonzero indexed output checked across angles. Original demo palette entry 160 is black, not missing geometry. Fixed the shared RTL sorted-object prepass incorrectly stepping 98 instead of 122 bytes, added a two-record sorted-object test. No firmware or ABI changes. RTL CI on aa73021 passed, including sorted-object stride test and both FPGA-facing regressions ([run 53047572032](https://github.com/mgkaiser/6502/actions/runs/53047572032)); physical FPGA unqualified. Full GCC + SDL dummy regression passed: CAMERA framebuffer 2,637 nonblack pixels in three visible colors, byte-identical headless/SDL frame, 100% CPU pacing at 97.8–99.9 host FPS, prior BASIC 17/17, REU 10/10, CUBELIVE, sprites/list/DMA retained. Added a dedicated Linux SDL emulator CI gate with build/results.txt artifact; first full run on aa73021 also passed ([run 53047572157](https://github.com/mgkaiser/6502/actions/runs/53047572157)). Shared/board RTL CI remains separate.
- Cross-engine differential regression: test-only headless Verilator model and independent emulator execute identical committed firmware and SD workloads. Five original BASIC regression suites, GDCLIST indexed pixels/status/REU input, paused CAMERA double-buffered indexed pixels and generated REU lists, isolated FAT image comparison and cross-engine reopen. Emulator and actual Verilator comparison passed on integration candidate ff5965f: BASIC 17/17, REU 10/10, list 5/5, math 6/6, division 5/5; three 61,440-byte indexed framebuffers matched, 25-byte GDCLIST input and both 44-byte CAMERA lists matched, GDC done status matched, both initial and saved 4 MiB SD images matched byte-for-byte and cross-engine reload passed. [Differential CI](https://github.com/mgkaiser/6502/actions/runs/53049245842), [emulator CI](https://github.com/mgkaiser/6502/actions/runs/53049245693), [RTL CI](https://github.com/mgkaiser/6502/actions/runs/53049245793), [BASIC firmware CI](https://github.com/mgkaiser/6502/actions/runs/53049245806) all green. Reconciled subsequent main affine-engine design and ROM banner changes; requalify the final integration tree before merge. Run `bash native/differential-test.sh`; results remain at `build/results.txt`. FPGA-specific compatibility and board qualification remain separate work. Blitter is implemented with instruction-boundary timing; precise arbitration remains parity work. No unsupported device is considered complete.
- User independently confirmed the merged cross-engine test on AppleClang 21 macOS (commit 74a0389, all 43 BASIC checks, three indexed frames, both geometry lists, initial/final 4 MiB cards and cross-engine reload match). CMake CMP0144 warning corrected by setting the policy when supported.
- FPGA feature-parity round: correct board top decode and logical keyboard FIFO/RESTORE, carry the established video register contract into the dual-clock renderer, programmable bases/maps/scroll/split, sprite flip/priority/opacity and sticky collision IRQ (line mailboxes), synchronous VRAM fill/copy blitter yielding to CPU and REU. Added actual CPU MMIO/keyboard/NMI test and FPGA-vs-native scanline/VRAM differential including all 64 expanded sprites and blitter interference. Shared RTL and FPGA CI passed on 57f3f13 ([run 53077162976](https://github.com/mgkaiser/6502/actions/runs/53077162976)): real CPU MMIO/FIFO/NMI, REU/GDC handshake, strided blitter with CPU/REU priority, 1,280 exact RGB pixels across five scanlines, all 64 expanded sprites and collision flags. No physical FPGA or exact cycle parity claim. Remaining work: boot the board-facing top with full firmware and a modeled SPI card, board transport/clock/reset constraints, BRAM/resource inference, synthesis, final video output and timing closure. New accelerators remain deferred until the parity milestone is qualified.
- Execute instructions and advance devices using virtual master-cycle deadlines, preserving ordered guest-observable state. Document approximate timing, keep RTL unchanged as reference, compare regression outputs and state, and qualify later 65CE02/APU enhancements separately.
- Keep benchmark results at `build/results.txt`; use 10,000 master cycles between scripted keystrokes by default in the emulator and enter GRAPHICS before running graphics demos. The initial headless smoke benchmark is not equivalent to the full Verilator CAMERA workload.

- **Board-facing firmware integration round:** add a test-only Verilator fixture for the unmodified FPGA top, phase-related 4× renderer clock, actual SD SPI pins and logical keyboard handshake. Share the native differential guest test. Boot-only gate checks BASIC arithmetic, catalog, create/save/load/run, byte-identical persistent SD images and opposite-engine reopen/delete/rmdir. Full gate additionally executes the five existing BASIC suites, compares GDCLIST indexed/RGB images, both paused CAMERA pages/lists, SPACE endpoint/glyph/renderer checks, and all four DMASHOW REU playback pages and restored palette. Run `bash native/fpga-test.sh --boot-only` before the full `bash native/fpga-test.sh`; the dedicated CI job and native differential gate both use isolated media and `build/results.txt`. **Accepted 2027-01-01:** the user's Mac Verilator 5.054 log at e954723 passed the boot-only and full board-facing gates, all 43 BASIC assertions, both CAMERA pages/lists, all four DMASHOW pages, exact GDCLIST indexed/RGB comparison, sprite endpoint/glyph/pixel tests and byte-identical initial/saved/cleaned SD images. Both native and board-facing [differential CI jobs](https://github.com/mgkaiser/6502/actions/runs/53171845690) passed; emulator, shared/FPGA RTL (Linux/macOS) and firmware CI are green. The tested software-first three-target simulation qualification is complete. Physical synthesis/timing/board bring-up remains unqualified. Next: consolidate the tested changes into main and continue internal development as directed. The community preview is on hold pending explicit owner approval.

**Integration target — one main branch, three execution targets:** the
functional emulator, native Verilator RTL reference and board-facing FPGA
are parts of one MGK-1 project, not independent products. Keep the public
ABI, firmware, SD format, programmer reference and hardware definitions
in the same repository. Merge the validated native-emulator development
branch back to main through an integration branch/PR; preserve main's
newer MGK#, 65CE02/coprocessor design notes and published ROM work, and
reconcile any actual ABI/ROM changes rather than overwriting them. Use
the emulator regression, native Verilator build/runtime and shared/FPGA
RTL checks as separate CI gates. Record remaining FPGA hardware feature
gaps transparently; require physical synthesis/timing qualification before
claiming board acceptance, not before merging correctly tracked source
work. After integration, make new features on short-lived branches from
main and update the emulator, shared RTL, FPGA integration (as applicable)
and contract together. Do not merge or replace main automatically as part
of a feature test round.

Historical simulator optimization and architecture notes below remain for reference. The integration candidate preserves the main-branch MGK# language, 65CE02 upgrade, floating-point coprocessor and affine-engine design proposals; the newer published ROM banner is reconciled without discarding functional changes in the feature ROM initialization.

## Native performance checkpoint — 2026-12-16

Verilator 5.054-62-ge4c94116f, GCC Release, VMware Xeon E5-2670 guest, one model thread, 10 million master cycles, all subsystems enabled. User-measured baseline 434635 cycles/s; native ISA 398746; LTO 433879; Verilator -O3 435342; GCC PGO 912874 (2.10x baseline). All runs reported 123 VSYNC and 32362 HSYNC falling edges. PGO training used idle headless workload; active workload benefit and full functional regressions remain unverified. Retain one thread and diagnostics ON by default. Next: validate profile consumption, train SDL with active geometry and GDC, then resume subsystem RTL optimization. Use native/build-pgo.sh for reproducible builds.


## Approved simulator target decision

8-bit Studio is retired as a supported target on `feature/native-verilator-current` and after its merge. Verilator is the supported native simulator; FPGA synthesizability and cycle-accurate hardware behavior remain requirements. Compatibility-only serialization, narrow buses, and other 8-bit Studio workarounds may be removed or redesigned, with regression tests and independent performance benchmarks. No requirement to preserve 8-bit Studio execution remains. This supersedes earlier simulator compatibility requirements below.


## High priority — BASIC hexadecimal support (after graphics debugging)
- Preferred: inline `$` hexadecimal numeric literals anywhere decimal literals are accepted, including 18-bit VRAM addresses and 24-bit REU addresses; accept upper/lowercase hex digits.
- If parser changes are too costly, implement `HEX$(number)` (hex string) and `DEC(string)` (numeric value) as the minimum fallback; ideally provide both literals and conversion functions.
- Preserve existing decimal syntax and string handling; test expressions, POKE/VPOKE, conversion round trips, invalid input and numeric range limits.
- Priority: immediately after graphics/palette debugging; do not interrupt current diagnosis.

## Next milestone (approved 2026-12-15): Native Verilator + SDL simulation

**Priority: next, before further GDC/geometry optimization or simulator-driven bus redesign.** Existing 8-bit Studio/Workshop wide-vector compatibility issues motivate an independent simulation backend, not changes to the hardware architecture.

- Preserve the current working checkpoint, existing simulator and firmware/RTL interfaces. Compile the actual shared Verilog with Verilator into a native macOS ARM64 executable; do not hand-emulate CPU/GDC logic.
- Add a separate C++/SDL host harness for clock/reset, display output, keyboard and SD storage integration; reuse existing ROM/SD images and build scripts. Document reproducible build/run steps.
- Boot BASIC, verify display modes, sprites, keyboard, storage, interrupts and DMA; run the existing regression suite and graphics demos including CAMERA.PRG.
- Benchmark identical configurations in both simulators: simulated cycles per second, emulated frame cadence, host FPS and GDC workload; profile wide buses before proposing RTL changes. Keep the 30 FPS presentation target.
- Retain 8-bit Studio as a compatibility/reference target. Document simulator-specific differences (including initialization and timing semantics); Verilator is not FPGA timing validation.
- Defer further GDC optimization until the native backend is validated and bottlenecks measured. Bitplane architecture remains a parked suggestion only. FPGA synthesis/timing remains a separate future validation step; no board purchase required for this milestone.

Status: approved scope only; implementation, build and runtime validation pending.

## Current checkpoint (2026-12-01)

Authoritative status: update this section with every implementation commit; distinguish source implementation, generated build and runtime validation. Historical proposals below are retained for context.

- Previous published ROM checkpoint: 17bf94be2610548e7f7ce2131e7ef51c8c7a2467. Disk commands, KERNAL API, GET$, simulator TESTS directory, banked RAM BPEEK/BPOKE and BANK.BAS are implemented. Cursor-key mapping deferred. FORMAT pending.
- New source implementation: MODE, PLOT, LINE, SCROLL, BLIT; bitmap at $10000 protects console maps/font. Appended tokens D2–D6 preserve existing token IDs. GRAPHICS directory contains FAN, SCROLL and MOSAIC demos; SD generator updated. Browser backend only.
- Build 102.1 failed at flow1.s(118), relative branch displacement 171; RTL regression passed. Extended statement dispatch moved out of upstream flow1.s to avoid branch growth. Rebuild pending.
- **Validation pending:** assemble firmware, regenerate ROM/SD images, verify graphics commands and demos, run existing BASIC regressions. Do not treat source changes as a published working ROM until CI succeeds and runtime tests pass.
- Next: verify graphics and existing sprite support, then interrupt-driven sprite movement and frame cycling as needed. FPGA parity, synthesis and timing remain unverified.

This roadmap tracks proposed improvements and implementation progress. See [the root README](../README.md) for the current register map. Preserve the existing browser simulator, CPU register interface, VRAM addresses, three display modes, 64 sprites and saved demo ROMs wherever possible. The experimental FPGA backend has not yet been simulation- or synthesis-validated.

## Planned: companion native emulator and 65CE02 CPU (2026-12-21)

Approved development scope; neither item is implemented or validated by this specification update. Prioritize the companion emulator to enable application development on the existing MGK-1 baseline, then qualify the CPU upgrade against both implementations.

### Companion native emulator

- Build an independent native C++ functional emulator alongside the Verilator RTL simulator, targeting the same MGK-1 specification and existing firmware, executable files, SD images, memory map, register definitions and KERNAL ABI. Reuse the SDL frontend and host-side infrastructure where practical, but implement guest-visible device behavior independently from RTL logic.
- Initial target: real-time operation at the existing 8 MHz guest CPU setting on the development host, plus uncapped/headless mode for application development and benchmarks. Measure achieved throughput; do not assume the target is met.
- Execute CPU instructions directly; use event-driven guest time for video/raster/frame timing, IRQ/NMI, timers, DMA and autonomous peripherals. Implement documented busy/completion, arbitration, side effects, fixed-point arithmetic, ordering, and scheduled page presentation. Fast paths must not change guest-visible behavior; split or schedule transfers when intermediate visibility matters.
- Cover the existing hardware baseline, including RAM/ROM banking, MMIO, REU/VRAM DMA, video modes, palette/sprites, GDC/geometry acceleration, keyboard, storage and implemented interrupt/peripheral features. Track unsupported or timing-approximate features explicitly. Keep hardware timing validation and FPGA sign-off in RTL, not the functional emulator.
- Share regression programs and deterministic initial conditions/input schedules between the native emulator and RTL. Provide optional instruction-retirement traces (PC, opcode, registers, flags), memory/MMIO transactions, peripheral events and checkpoint comparisons of RAM, VRAM, rendered frame hashes and disk contents. Report the first meaningful divergence; distinguish expected timing differences from architectural differences.
- Treat the two implementations as independent diagnostic controls: emulator-only success suggests an RTL problem; RTL-only success suggests an emulator problem or missing specification; failure in both suggests application, shared firmware or specification issues. These are investigation leads, not proof.
- Suggested milestones: CPU/memory/ROM boot; BASIC/KERNAL and storage; video and interrupts; DMA and graphics accelerators; full regression parity and performance profiling. Existing RTL simulator remains maintained and selectable.

### 65CE02 CPU upgrade

- Target documented 65CE02 instruction-set compatibility as an enhanced CPU option, including the Z register, relocatable base/zero page, extended addressing and branch modes, stack behavior, and architecturally defined flags, decimal arithmetic and interrupt behavior. Preserve compatibility with documented instructions used by existing MGK-1 firmware and applications; audit opcode collisions, undocumented legacy opcodes, timing assumptions and CPU-personality differences.
- Keep the current CPU core available as an independently selectable reference/rollback until the new core is qualified. Maintain the established MGK-1 memory map, ROM banking, MMIO, DMA, IRQ/NMI and KERNAL ABI; update firmware conventions for new CPU state, including interrupt preservation where applicable. Do not import 4510 memory mapping or 45GS02 extensions as part of this scope.
- Evaluate existing 65CE02/4510-compatible cores (including the MEGA65 45GS02 VHDL implementation as a possible reference); verify license, dependencies, synthesizability and suitability for the SystemVerilog/Verilator toolchain before reuse. Exact implementation choice remains open.
- Aim to eliminate redundant instruction cycles where feasible. Instruction prefetch, ready/valid memory handshakes and elastic pipelining are candidate microarchitectural improvements; a truly clockless implementation is exploratory, not required for the upgrade. Preserve ordered guest-visible bus effects, self-modifying code coherence, interrupt boundaries and avoid speculative side-effecting MMIO reads.
- Add a corresponding 65CE02 mode to the native emulator; validate both against independent instruction/flag/addressing/interrupt tests, existing 6502-mode regression programs, and 65CE02-specific test binaries built with ca65. Compare architectural state and observable device events, not mandatory equality of old CPU cycle counts. Update the documented CPU timing model and benchmark latency, throughput and RTL simulation performance separately.

## Proposed subproject: MGK# language (2026-12-29)

- Design exploration only: a C-like structured assembly language with inline ca65, readable source-to-source translation, 16-bit-oriented calling conventions, and relocatable direct/base-page stack frames.
- Optional REU far heap: explicit owned region, fixed N × M whole-object cache buffers (M = maximum object size), managed handles, bidirectional residency tracking, DMA fetch on miss and dirty writeback on eviction. No coherence with direct DMA into the managed region.
- Position-independent code and executable overlays are a separate workstream, not part of the far-heap implementation.
- Required native floating-point support: compile ordinary float expressions, conversions, comparisons and math intrinsics to the [APU](COPROCESSOR.md) automatically; define stack/ABI ownership and target-specific opcode or MMIO/KERNAL code generation.
- See [MGK# language design](MGKSHARP.md) for the captured design, open decisions and proposed milestones. No implementation or validation is claimed.

## Proposed subproject: floating-point arithmetic coprocessor (2026-12-31)

- Design exploration only: stack-based asynchronous APU inspired by the Intel 8231/8087, targeting native Microsoft BASIC floating-point compatibility (verify actual packed format/FAC and rounding first). Candidate 16-entry operand stack with explicit overflow/underflow and exception handling; use FPGA arithmetic/DSP resources rather than copying historical microcode.
- Separate persistent scratch register bank (candidate 16 × 40-bit slots) in addition to stack; direct FPLD/FPST, register FPPUSH/FPPOP, proposed FPMOV and optional register-operand arithmetic. FPCLR preserves slots. Avoid CPU RAM transfers for resident operands; MGK# register allocation and BASIC temporary reuse must respect ownership, spills, coherence and call/interrupt ABI.
- Proposed extended CPU mnemonics FPPUSH, FPPOP, FPEXEC, FPEXECASYNC (or asynchronous default), FPWAIT, FPCLR, FPSTATUS and FPDEPTH; optional FPABORT. Preserve conventional MMIO/KERNAL access, current CPU compatibility and existing integer/Q8.8 MPU, IRQ, DMA and graphics behavior. Opcode/register allocation, ownership, busy/interlock, interrupt and recovery contracts are open.
- Arithmetic and conversion commands, stack operations, constants, transcendental functions including SIN/COS and combined SINCOS. Candidate quarter-wave trig LUT with interpolation, radians for BASIC and optional native binary phases for graphics. Linear interpolation alone does not provide full 32-bit mantissa accuracy with small tables; assess higher-order interpolation, argument reduction, near-zero/large-angle accuracy, quantization, endpoint handling, BRAM/DSP cost and shared-resource contention against a high-precision reference before selecting a design.
- Required language deliverables: MGK BASIC transparently accelerates existing numeric expressions/functions via APU-backed arithmetic entry points (no source changes); MGK# supports a native float type, automatic APU expression lowering and hardware-backed math intrinsics. Preserve software/reference paths and validate actual hardware use and ABI/rounding/error compatibility.
- See [floating-point coprocessor design](COPROCESSOR.md) for architecture, command semantics, trig-table bounds and caveats, alternatives, open decisions and validation milestones. No implementation, synthesis or runtime validation is claimed.

## 1. Hardware reliability and FPGA readiness

| Priority | Task | Goal |
|---|---|---|
| Critical | Automated Verilog testbench | Catch regressions before committing; exercise CPU VRAM accesses, all display modes, sprite overlap, expansion, clipping, raster interrupts and scanline deadlines. |
| High | Single master clock with clock enables | Simplify clock-domain timing rather than distributing internally generated clocks. |
| High | Vivado synthesis and timing analysis | Measure actual resource usage, block RAM inference and achievable clock speed; target Tang Mega 138K non-Pro initially; see FPGA capacity and cost tracking.  |
| High | Synchronous palette lookup | Improve timing and memory inference; account for pipeline latency. |
| High | Standard VGA output | Adapt native 256x240 output to 640x480, doubling pixels and adding borders. |
| Medium | Renderer overrun detection | Detect missed scanline deadlines. |

Also complete board clock generation, pin constraints and timing verification. Validate the scheduled VRAM controller and banked scanline buffers before expanding functionality. Keep browser and FPGA behavior consistent where practical.

## 2. Video chip enhancements

- **Hardware scrolling:** Independent X/Y pixel-level scroll registers, allowing tile maps to scroll without copying VRAM.
- **Raster mode switching:** Switch bitmap/tile modes partway down the screen for effects such as a scrolling playfield with a stationary status panel. Define timing relative to scanline prefetch.
- **Sprite collision detection:** A 64-bit collision bitmap exposed as eight byte-wide registers, identifying sprites whose opaque pixels overlap. Optional IRQ.
- **Sprite flipping and layering:** Use remaining sprite mode bits for horizontal flip, vertical flip and background priority, without duplicating glyphs.
- **Hardware blitter:** Copy and fill rectangular VRAM areas without CPU intervention, particularly useful in bitmap mode.

## 3. Programmable video memory layout

Introduce programmable base addresses for the bitmap framebuffer, tile maps and character definitions.

Benefits:
- Multiple bitmap framebuffers and page flipping.
- Multiple character sets.
- Larger tile maps for scrolling.
- Instant screen switching.
- Off-screen graphics storage.
- Flexible memory layouts for different games.

Keep the palette and sprite descriptors fixed at the top of VRAM (palette $3FD00-$3FFFF, sprites $3F900-$3FCFF). Consider using $7FFF as an extended register selector to expand the video register space without consuming additional CPU addresses. The browser protocol uses $7FFF index and $7FFE data. Reset defaults should preserve existing demos.

## 4. Sound chip

Implement a separate sound peripheral.

| Feature | Proposed specification |
|---|---|
| Voices | 8 independent |
| Waveforms | Square, triangle, sawtooth, noise |
| Frequency | 16-bit phase increment |
| Volume | Independent per voice |
| Stereo | Programmable left/right balance |
| Envelope | Hardware ADSR |
| PCM | Optional sampled audio channel |

## 5. Standalone computer peripherals

| Peripheral | Purpose |
|---|---|
| Bank-switched RAM | Expand beyond the 6502's 64 KiB address space |
| SPI controller | SD card storage |
| UART | Serial console and program loading |
| Keyboard controller | Standalone operation |
| Hardware timers | Accurate timing independent of video |
| Game controller ports | Joystick and gamepad input |
| Interrupt controller | Manage multiple peripheral IRQ sources |
| Boot ROM | Load executable programs from SD card |

## 6. Hardware acceleration

Use the faster internal video clock to offload expensive operations from the 6502.

| Operation | Accelerator |
|---|---|
| Clear screen | VRAM fill |
| Move graphics | VRAM copy |
| Draw rectangles | 2D blitter |
| Draw lines | Bresenham line engine |
| Transfer CPU RAM to VRAM | DMA |
| Multiply and divide | Math coprocessor |

Memory arbitration and renderer deadlines must be preserved when adding accelerators.

## 7. Suggested implementation order

1. Verify FPGA architecture: testbench, synthesis, clocking and timing.
2. Programmable video addresses: page flipping, larger maps and flexible VRAM allocation.
3. Hardware scrolling: smooth scrolling with minimal CPU overhead.
4. Sprite enhancements: flipping, priority and collision detection.
5. Blitter and DMA: accelerate graphics operations.
6. Sound chip: eight-channel programmable audio.
7. Storage and peripherals: turn the design into a standalone computer.

The next functional additions should be programmable video base addresses and hardware scrolling, after validating the FPGA memory subsystem. Actual synthesis resource usage and hardware timing remain unknown.

## Implementation progress

Browser RTL now includes programmable video bases, map dimensions, scrolling and sprite X/Y flipping. Other roadmap items remain pending. FPGA parity and simulation validation remain pending.

Browser RTL additionally implements split mode, sprite collision/IRQ, background priority and rectangular blitter. FPGA parity and demo/testing remain pending.

Browser keyboard FIFO and polling showcase implemented; FPGA keyboard input remains pending.

ROM banking implemented in both tops: $7FFD, seven switchable banks plus fixed upper ROM (128 KiB total). BIOS bank-call ABI remains future work.

BASIC: bank 1 interpreter, fixed console BIOS, bank 0 font, fixed startup configuration, MGK banner, block cursor, scrolling, Ctrl+C/Esc integration and automated ROM publication. Startup observed in browser; BREAK/CONT and cursor execution need verification. Future work: safe storage hooks, graphics keywords, demo launcher, FPGA console parity and BASIC execution regression tests. Persistent SD storage remains shelved.

## MGK extension firmware

See [extension reference](../firmware/basic/README.md). Banks 2–6 are assembled reserved stubs for storage, graphics, monitor, sound and expansion. Fixed BIOS jump entries $FFD0/$FFD3/$FFD6/$FFD9/$FFDC provide CLS/COLOR/LOCATE/DEMO/bankcall. The initial bankcall is non-reentrant and calls entry $8000 only. Runtime verification is pending.

### Arithmetic regression
- User reproduced `?1+1` failing with `?SN ERROR IN 11736`, independent of VRAM and loops. Identified upstream OSI FRM_STACK2 return-address increment without page carry as a plausible layout-sensitive cause; selected upstream carry-aware implementation locally. Rebuild and runtime confirmation pending; do not mark resolved until arithmetic and FOR/NEXT tests pass.
- Firmware rule: keep conditional branches local, use inverse branch plus JMP or long-branch macros for distant targets, and verify assembly before declaring completion.

### Sprite service increment
- Build 104.1 and RTL 151 passed; user confirmed good checkpoint. Source adds fixed-ROM NMI service for eight sprites, DDA movement and independent frame cycling, tokens D7–DB, reserved RAM $7B00–$7B83. Short non-prefix command names avoid tokenizer ambiguity. Hardware still supports 64 sprites; software service initially limited to eight. Build/runtime validation pending. Verify NMI register preservation, timing, animation and arithmetic before expanding.

## Approved architecture migration (2026-12-01)
Rollback: checkpoint/pre-reu-memory-map at 4bc6936704aa28547484d6daa237d8dcb1d33c3a.
This section supersedes earlier memory-map and banked-RAM plans. Memory-map migration implemented and boot confirmed; REU stages pending.

- $0000–$BEFF: unbanked RAM; $BF00–$BFFF: 256-byte I/O page; $C000–$DFFF: fifteen selectable 8 KiB ROM banks; $E000–$FFFF: fixed 8 KiB ROM. Physical ROM remains 128 KiB.
- Existing I/O offsets move from $7FF0–$7FFF to $BFF0–$BFFF. Reserve $BF40–$BF7F for sound and $BFC0–$BFCF for REU. Unassigned ports must not alias video registers.
- Remove CPU-mapped expansion RAM; replace with REU-style DMA. Preserve BASIC token IDs; explicitly document replacement semantics for BPEEK/BPOKE rather than silently reusing tokens.
- REU address width 24 bits; physical capacity configurable. Support main RAM/REU transfers, then asynchronous REU/VRAM transfers in both directions. VRAM-only transfers must not stall CPU execution except contended CPU VRAM accesses; renderer deadlines take priority. Busy, completion, error and optional IRQ status; latch descriptors at start; reject invalid addresses and writes into ROM/I/O. VRAM addressing must cover all 256 KiB (18 bits), not just the 16-bit CPU address field.
- Stage 1: relocate I/O and workspace, repartition BASIC and showcase, rebuild ROM layout and update both tops and tests together. Preserve fixed KERNAL entry points. Generate linker-based ROM utilization map. Stage 2: REU main RAM DMA and tests. Stage 3: VRAM DMA arbitration and asynchronous execution tests. Stage 4: BASIC/KERNAL APIs and preloaded demos.
- Keep conditional branches in range; verify assembly, ROM bank boundaries, arithmetic, disk, sprites and DMA before merging. Do not publish incompatible generated ROMs to main.

## Physical standalone computer workstream
Deliver a real FPGA-module-based motherboard/carrier PCB, editable KiCad schematic and PCB layout, production Gerber/drill files, full-system BOM, pin constraints, assembly instructions and bring-up tests (see Carrier board manufacturing and complete-system BOM below). Boot directly into MGK BASIC without a host PC. Prototype on a development board first; FPGA selection pending synthesis and memory bandwidth analysis. Baseline memory 48 KiB RAM + 128 KiB ROM + 256 KiB VRAM before REU. Evaluate internal BRAM versus external SRAM/SDRAM and preserve asynchronous REU/VRAM DMA. Proposed RP2040-class USB HID input coprocessor with a four-port USB hub, supporting keyboard, mouse and two simultaneous HID joysticks/joypads; SPI/UART link to FPGA input registers/FIFO (see Input coprocessor below); optional direct PS/2. Prefer DVI-compatible TMDS digital video over HDMI connector, optional VGA DAC; validate timing, electrical interface and full palette output. Include SD SPI, configuration flash, clock, power/reset, JTAG, stereo DAC, controller ports and USB power protection. No electrical schematic or component selection validated yet. See [physical hardware workstream](https://chatgpt.com/space/page_5c989c30f1c08191aea01b233b0bf0a1).

## Carrier board manufacturing and complete-system BOM

- Design a custom carrier/motherboard PCB onto which the selected FPGA module and all auxiliary modules/components attach. Use the module manufacturer's footprint, connector pinout, voltage/current requirements and mechanical drawings; validate module availability, pin assignment, mounting, power budget, thermal clearance, signal integrity and connector access before finalizing the board. Preserve the USB input coprocessor, video, SD, audio, storage, clock/reset, programming and expansion requirements. FPGA module selection remains pending; do not assume a bare FPGA package or fixed module footprint until selected and validated.
- Required version-controlled design sources: editable KiCad schematic and PCB project, custom symbols/footprints or reproducible library references, FPGA pin constraints and connector mapping, board outline/dimensions, mounting holes, mechanical clearances, layer stackup, fabrication notes and relevant electrical specifications. Keep documentation aligned with board revision and FPGA/MCU firmware versions.
- Required fabrication release: production Gerber files for all applicable copper, solder mask, silkscreen and board outline layers (plus paste layers where applicable); plated/non-plated Excellon drill files; stackup/fabrication README with material, thickness, copper weight, finish and special requirements; package as a revisioned manufacturer-ready archive. Include pick-and-place/centroid files, assembly drawings and assembly BOM if contract assembly is intended. Run ERC/DRC and independently inspect generated fabrication layers/drills and module/connector footprints before release. Preserve editable sources alongside the fabrication outputs.
- Required complete-system bill of materials: include the fabricated bare carrier PCB, exact FPGA module, all populated carrier components and auxiliary modules (USB host MCU/hub, regulators/power protection, memory/storage where external, connectors, passives, clock/reset, video and audio hardware, programming headers, and applicable mounting hardware), plus all off-board items required to assemble and operate a standalone MGK-1 (power supply and cables, SD card, custom 3D-printed enclosure (editable CAD and STL/3MF print files, accessible ports/controls, thermal ventilation and verified board fit), standoffs/fasteners, keyboard and display connection; mouse, two HID controllers and other optional accessories identified separately). Include any required programmer/debug adapter as a bring-up tool, separately from items installed in each finished computer. Distinguish components already included on the FPGA module from items to purchase separately; distinguish required, optional and do-not-populate items.
- BOM deliverables: editable machine-readable CSV and readable procurement/assembly list, reference designators where applicable, description/value, package/footprint, quantity per system, manufacturer and exact manufacturer part number or module SKU, sourcing links/distributor order codes, approved alternatives and compatibility constraints, and estimated unit/extended costs with currency/date. Unknown items remain explicitly TBD until verified. Include total estimated carrier-board and complete-system costs with PCB fabrication/assembly costs distinguished; avoid double-counting modules or external accessories. Supply a complete purchase checklist usable to build one functioning unit.
- Release assembly sequence, connector orientation and pinout diagrams, programming/firmware installation instructions, initial power/rail checks, POST and standalone boot-to-BASIC acceptance tests, plus functional tests for storage, video/audio, keyboard/mouse/two joypads and other populated peripherals. No manufacturing release until the board design passes checks and the prototype is validated; label initial Gerber/BOM outputs as prototype revisions until bring-up is complete. Board fabrication and purchasing are separate tasks, not authorized by recording this specification.

## Input coprocessor (USB HID)

- Physical target: four powered USB host ports via a board-integrated four-port hub connected to the RP2040-class MCU native USB host controller (full/low speed). Support a keyboard, mouse and two standard HID joysticks/joypads concurrently, without dedicating ports to particular device types. Prototype with a powered external hub first. Use TinyUSB or equivalent USB host stack; configure and validate capacity for at least four devices, a hub, and composite/multiple HID interfaces. The RP2040 can hardware-poll up to 15 interrupt endpoints, not 15 arbitrary devices; account for hub and multi-interface endpoints. Validate simultaneous polling, hub interoperability, low/full-speed devices, VBUS current budget, overcurrent protection and hot-plug behavior before motherboard sign-off.
- MCU owns USB enumeration, HID report descriptor parsing, keyboard translation/modifiers, keyboard LED output, mouse relative movement, button/axis normalization, connection state and stable player assignment. On disconnect clear stale pressed keys/buttons, neutralize affected controller axes and prevent stuck inputs. Standard HID controllers are the baseline; vendor-specific protocols are optional future work. Optional direct PS/2 remains available as a design alternative. Keep the MCU/USB transport separate from guest application semantics.
- MCU-to-FPGA transport: prefer SPI with ready/interrupt notification and framed device/event updates; UART remains an alternative. Define framing, flow control, recovery/resynchronization, overflow handling and versioning before implementation. FPGA holds guest-visible input state so the 65C02 never participates in USB transactions.
- Keyboard: preserve the existing 16-byte keyboard FIFO and current $BFF8–$BFFA MMIO compatibility, KERNAL/BASIC behavior and IRQ source 2 (FIFO nonempty level). Define optional raw press/release facilities separately if needed; do not change existing character semantics.
- Mouse: expose signed relative X/Y motion accumulators, button bitmap and signed wheel movement. Define atomic snapshot/consume semantics, overflow indication, and lossless accumulation between guest reads within the documented range. Joypads 1 and 2: independent current button/D-pad bitmaps, signed normalized analog axes, connection/status flags and neutral disconnected state. Define register widths, coherent snapshots and optional input-change notification; assign new MMIO addresses/IRQ routing only after checking the authoritative map. No new address or IRQ allocation is approved by this section.
- Keep FPGA RTL, native emulator and host-driven RTL simulation guest interfaces in parity. Native host input should feed the same logical event/state model, without emulating USB electrical signaling. Provide deterministic injected events and regression tests for simultaneous typing, mouse movement/wheel/buttons, both controllers, hot-plug/reassignment, modifiers, overflow, disconnect/reconnect, transport faults and IRQ behavior. Input timing must use guest time during deterministic replay, independently of host frame presentation. Retain current keyboard regression coverage.
- Preserve the existing optional MCU-assisted firmware upload/recovery concept; do not make USB input handling dependent on it. MCU and hub part numbers, bus implementation, register allocations, firmware and board electrical design remain pending hardware prototyping and validation. Complete current emulator/FPGA parity before implementing this new feature.

## Firmware shadow RAM and boot recovery
The 128 KiB system ROM shall be implemented as hardware-write-protected shadow RAM loaded from persistent SPI flash at cold boot. Keep only minimal immutable bootstrap/recovery logic in the FPGA configuration, preferably a Verilog state machine. Hold the 65C02 in reset, select and validate the firmware image (length/version/checksum), copy all 128 KiB, enable write protection against CPU and DMA, then release reset. CPU map remains $C000–$DFFF banked and $E000–$FFFF fixed. Separate firmware updates from FPGA synthesis/configuration. Support USB and SD updates, with JTAG emergency recovery; retain factory recovery and current/previous flash slots, verify inactive slot before activating, and provide a physical recovery button. Optional controlled per-bank unlock and RP2040 direct shadow-RAM upload for development; default locked, fixed recovery protected. Exact flash partition, memory placement and unlock protocol pending FPGA selection and implementation. Test corrupt image, interrupted update, recovery, and write protection.

## Interrupt controller
Approved 32-source IRQ controller at $BF80–$BF8F; see [interrupt specification](../firmware/INTERRUPTS.md). Implement during architecture migration, including KERNAL dispatch and tests; sprite NMI migrated to VBLANK IRQ. Core implemented; final diagnostic retest pending.

## NMI / RESTORE
Reserve NMI for user-initiated RESTORE/debug break, not normal peripherals. Dedicated debounced physical RESTORE button, optional keyboard shortcut; generate one NMI edge per press, independent of IRQ masks and CPU I flag. Fixed firmware recovery handler restores bank, console and interrupt configuration, safely quiesces autonomous sprite/DMA operations, and returns to BASIC READY preserving program when interpreter state permits; otherwise warm restart. Do not interrupt storage writes unsafely; preserve filesystem integrity and report recovery limitations. Optional debugger interception. RESET and cold-boot firmware recovery remain separate. All routine peripheral interrupts use IRQ. Test SEI loops, banked execution, DMA stalls, repeated presses and recovery during disk activity. Implementation pending.

## Power-on self-test (POST)
Cold boot: immutable bootstrap verifies firmware image integrity and shadow RAM loading before releasing CPU. Firmware then checks main RAM (before BASIC initialization), VRAM, configured REU, ROM bank mapping/write protection, interrupt controller, timers, and peripheral communication. SD absence and keyboard absence are nonfatal; distinguish optional missing devices from hardware faults. Display diagnostic status and detected memory capacities; use independent LED error codes if video fails. Fatal boot faults enter recovery rather than execute invalid firmware. Quick POST by default; extended destructive memory diagnostics available via boot option or diagnostic utility, with explicit warning when user data may be lost. Warm reset and RESTORE do not run destructive POST. Include watchdog/timeouts, fault injection tests, and documented diagnostic codes. Exact test algorithms, boot timing and LED assignments pending implementation.

## Additional approved system requirements
- Hardware debugger: independent host interface, halt/resume/single-step at instruction boundaries, CPU register inspection, RAM/VRAM access, execution breakpoints and data watchpoints, shadow firmware upload, at least 256 bus transaction trace entries. Define safe arbitration and debugger access controls.
- Expansion connector: proposed slot-aware, FPGA-master 3.3 V SPI peripheral bus with four independently selected logical slots and two initial internal card positions, stackable keyed mezzanine or riser/backplane, separate per-slot IRQ, power/ground and no hot plugging. Preserve $BFD0–$BFDF reserved indexed expansion window and proposed PIC source 14; each slot has its own 16-bit local address space. Include bounded discovery/ID, deterministic arbitration/error handling and expandable 3D-printed enclosure. Exact connector/pinout, protocol, current, clearance and ABI are provisional. See [slot-aware expansion specification](../hardware/carrier-rev-a/EXPANSION.md). This refines the previous parallel address/data bus concept; no implementation or procurement authorized.
- Battery-backed RTC and persistent configuration; BASIC DATE$/TIME$ and FAT16 timestamps. RTC validity and battery failure handling.
- Programmable CPU clock enable: target 1, 4, 8, 16 MHz and maximum timing-closed speed; independent video/audio/timer/DMA timing. Actual rates subject to synthesis.
- Four programmable hardware timers and 32-source IRQ controller at $BF80–$BF8F. Pending/enable/ack 32-bit little-endian bitmaps at $BF80/84/88; vector $BF8C returns lowest enabled pending ID or $FF; global enable bit 0 at $BF8D. Event latches set even masked, set wins simultaneous ACK; level sources clear only when device condition resolves. Fixed KERNAL dispatcher preserves A/X/Y and bank, separates BRK, uses 32 RAM handler pointers, bounded dispatch. Sources 0 VBLANK, 1 raster, 2 keyboard, 3 REU, 4 blitter, 5 sprite movement, 6 sprite animation, 7 collision, 8 audio, 9–12 timers, 13 UART, 14 expansion; remaining reserved. NMI exclusively RESTORE/debug, not routine peripherals. Migrate sprite NMI to IRQ. Exact timer registers and ABI addresses TBD.
- Sprite-to-sprite and sprite-to-background collision detection with latched status, BASIC query such as COLLIDE(1,2); define transparent pixel and collision semantics.
- Eight-voice synthesizer plus DMA-fed PCM channel, buffered playback with underrun status/IRQ; REU feeding audio without unnecessary CPU stalls. Sample formats/rates TBD.
- Hardware identification registers: hardware revision, FPGA build, installed memory capacities, video modes and peripheral capabilities.
- Front panel: power, RESET, RESTORE, factory RECOVERY, power/SD activity and software-controlled status LEDs. Warm reset versus cold firmware reload; independent diagnostic LED codes.
- POST: quick cold-boot diagnostics and optional extended destructive tests; validate firmware, memory, banking/protection, interrupts, timers and peripherals; optional absent devices nonfatal, fatal faults enter recovery. Report detected capacities and results before BASIC READY.
All requirements are design scope, not completed implementations. Register allocations outside explicitly reserved ranges, component selection, electrical details and performance targets require validation. Preserve rollback checkpoint and existing software compatibility where practical.

## World, camera and physics subsystem
Approved: [world, camera, collision and physics specification](../firmware/WORLD_PHYSICS.md). Pair-specific pixel collision, offscreen simulation, platform physics and extended maps with independent camera. Implementation pending.

### Migration implementation checkpoint
CPU top-level decode migrated to BF00 I/O, C000 banked ROM and E000 fixed ROM; CPU-mapped expansion RAM removed. This intermediate source commit is not bootable until ROM module, firmware, generated images and tests are migrated. BPEEK/BPOKE token IDs reserved, implementation removal pending.

ROM RTL now implements fifteen 8 KiB banks and one fixed 8 KiB bank; ROM banking test updated. Firmware I/O, disk and sprite workspace references relocated; BPEEK/BPOKE reject use while retaining tokens. Generated images, BASIC linker and showcase migration remain pending; do not use this checkpoint as a boot image.

Migration build candidate: linker separates BASIC extensions into fixed ROM at F100; showcase copied from banks 3–5 into RAM at 4000 (DEMO destroys BASIC session). Branch CI enabled; validation and generated image publication pending.

Fixed CI Python syntax failure in showcase relocation (run 46905480165); subsequent assembly validation pending.

Removed duplicate stale build-script tail causing unmatched parenthesis in CI 46906172785. RTL CI now builds fresh firmware rather than comparing against the obsolete demo layout. Successful migration builds publish only to architecture/reu, including ROM_MAP.md. Validation pending.

### Standalone diagnostics
User confirmed migrated ROM boots; main fast-forwarded and checkpoint/post-memory-map preserved. DEMO now targets ca65 diagnostic image in banks 3–5, loaded at $4000. Initial tests cover upper RAM $A000–$B7FF, bank selector/fixed ROM byte, four VRAM regions and unmapped I/O. P/F results and total displayed; reset exits. Legacy showcase source retained for console font extraction. Full RAM/address alias, CPU instruction, SD, graphics rendering, BASIC, interrupt/timer and REU coverage pending. Build and runtime verification pending. Main publication restored.

### Regression gate expansion
DEMO now tests lower/upper RAM outside loaded image with complementary patterns, CPU arithmetic/decimal/stack/page crossing, VRAM pointer carry and 256-byte advance. ROM RTL test exercises every valid bank. BASIC MATH and VIDEO now assert expected results; obsolete BANK test no longer invokes removed banked RAM commands. See tests/REGRESSION.md for repeatable gate and limitations. Build/runtime results pending. Next: validate gate, implement IRQ/timers and RESTORE, then REU main RAM DMA, asynchronous VRAM DMA, BASIC/KERNAL APIs and regression cases for each.

Added TESTS/ALL.BAS master unattended BASIC regression with numbered cases, expected/actual values and totals; disk/interactive tests separate. DEMO RAM/VRAM mismatch output includes address/region and bytes. Remaining diagnostic failure detail and runtime validation pending.

User runtime: DEMO all six checks pass. ALL.BAS POW/SQR display expected integers but exact equality fails; use 0.0001 tolerance only for these approximate functions. LEFT$ returns numeric .000001; RIGHT$, MID$, CHR$, STR$, ASC confirmed correct. Patched upstream legacy SUBSTRING_SETUP return-address increment to propagate page carry (suspected layout-sensitive cause, not yet verified against linker addresses or runtime). Preserve token ABI. Rebuild and rerun ALL.BAS pending.

Runtime retest: LEFT$ fixed, ALL.BAS 16/17 pass; POW delta +3.66211E-04 (~1.43 ppm). Approximate assertions now use 10 ppm relative plus 1E-6 absolute tolerance; exact tests unchanged. Final rerun pending.

### Regression baseline confirmed
User confirmed all 17 master BASIC assertions pass after tolerance adjustment; earlier DEMO 6/6 pass. Checkpoint/regression-pass preserves current main. Separate disk, interactive and physical FPGA tests are not confirmed by this result. Next implementation: 32-source IRQ controller with RTL and firmware regression coverage.

### IRQ controller implementation
Added BF80–BF8F pending/mask/W1C/vector/global controller, both tops, vblank/raster events, browser collision level, fixed IRQ dispatcher and 32 RTS handler pointers at BBC0–BBFF. Sprite service moved from NMI to source 0; NMI disconnected pending RESTORE. Existing sprite tokens and F006 entry preserved. IRQ RTL test added to both CI workflows. FPGA collision source remains unavailable. Build, runtime and sprite regression pending; verify CPU indexed-indirect JMP support and foreground sprite record synchronization.

Build 116.1: user confirms existing regression suite passes after IRQ integration. Dedicated on-machine IRQ delivery/dispatch tests, sprite movement/animation runtime verification and atomic sprite record updates remain open before timers.

IRQ closeout implementation: mask CPU IRQ during sprite record mutations after parsing; STOP restores prior status. DEMO saves boot sprite handler before destructive RAM test, installs bounded four-vblank wrapper, invokes actual dispatcher and sprite service, checks IRQ count, X/Y, remaining movement, frame and VRAM sprite coordinates/glyph low byte. Failure expected/actual hex; reset exits. Runtime confirmation pending; no claim of pass yet.

IRQ diagnostic runtime: Q/X/Y/M/F/U pass; W expected 10 got 3A, G expected 10 got 50 (hex). Diagnostic report calls COUT, which changes VRAM pointer; reinitialize all pointer bytes and increment before W/G reads. No sprite service changes. Retest pending.

Documentation refresh: root README rewritten around current map, BASIC, SD, diagnostics and IRQ implementation; BASIC and IRQ references updated. Historical roadmap entries retained as development history, not current status. KERNAL reference and computer.svg not audited in this pass.

Documentation: added root BASIC.md with full locked token inventory, standard syntax, MGK extensions, examples and limitations; refreshed KERNAL ABI and ca65 include, current architecture SVG, and README links. No executable changes. Inherited optional BASIC syntax and SVG rendering not independently tested.

Timer RTL initial implementation: four 16-bit CPU-clock timers at BF90–BF9F (previous joystick reservation must relocate), reload low/high, control bit0 enable bit1 periodic, count high/reload strobe. IRQ sources 9–12. Period reload+1 clocks. Both tops wired. Tests, firmware API, direct video and RESTORE remain pending. No runtime validation yet.

Timer regression added: CI timers_tb checks one-shot isolation, masked pending, priority, periodic and disable; DEMO H and 0–3 check masked pending and actual CPU IRQ handlers with bounded waits. CI and browser results pending. Sprite concurrency and register preservation specific timer tests still outstanding.

Version policy: development builds remain 1.<CI run number>, with .<attempt> appended only for reruns. Local builds use 1.<UTC timestamp>. First release will explicitly transition to 2.0; CI does not increment major version.

Product identity: MGK-1 Personal Computer, MGK BASIC and MGK KERNAL. Startup banner uses 32-column title, version and CPU/VRAM specification; original Microsoft copyright retained. Build and browser verification pending.

Build 1.125 failed: INIT exceeded BASROM by 6 bytes; relocate QT_BASIC and trailing copyright into fixed MGKEXT using pushseg/popseg. RTL 187 failed due reversed positional IRQ testbench ports; use named connections. Retest pending.

Browser 1.126 boots but splash prints garbage after 47103 BYTES FREE. OSI QT_BYTES_FREE falls through into QT_BASIC without a terminator; moving only QT_BASIC broke the contiguous string. Relocate both labels together into MGKEXT. Browser retest pending.

Startup layout: print MGK-1 banner and copyright before dynamic free-memory count. Explicitly terminate QT_BYTES_FREE and print QT_BASIC separately; both remain in fixed ROM. CI and browser verification pending.

Phase 1 closeout: BASIC build 128 passed; timer periodic test waits one additional clock for registered event observation. RTL and browser retest pending.

User confirmed build 1.129 all tests pass. Phase 1 direct video register migration: browser BF00–BF35 direct, BF36–BF3F and BFFE/BFFF reserved; console and BASIC graphics migrated, video testbench updated. FPGA extended video remains unsupported; CI and browser validation pending. RESTORE and interrupt API remain outstanding.

Phase 1: CI BASIC 130 and RTL 193 passed. Add fixed IRQ API F009/F00C/F00F, timer register documentation, deferred RESTORE NMI request at BB84, browser raw $1C and FPGA restore_n. Safe polling recovery only; hard lock recovery, browser key forwarding, API regression and CI verification outstanding.

User confirmed all browser tests including RESTORE, direct registers, DEMO and BASIC regression pass. Added DEMO J/E/D/N/Z tests of fixed IRQ API, real timer delivery, masked pending, I preservation and source bounds. New build and browser test pending before Phase 1 checkpoint.

DEMO pagination: pause every 26 output lines, prompt for key, clear screen and continue; final summary remains visible. User reported scrolling made diagnostics unreadable. Browser validation pending.

Fixed repeating DEMO header: 260-byte header exceeded 8-bit index; now uses 16-bit pointer. Count each individual report once (24 current tests), exclude summary, show decimal executed/passed/failed and T result, halt. CI/browser verification pending.

## Phase 1 browser baseline accepted
Build 1.134: user confirmed DEMO 24/24 passed, BASIC firmware CI 134 and RTL regression 197 successful. Earlier browser BASIC, RESTORE and direct register tests passed. Phase 1 browser milestone accepted; physical FPGA feature parity and hardware validation remain outstanding. Next: REU/DMA. Tested source bcbcd676608167b76a6258743ca8c9ea307c1986.

Phase 2 step 1: standalone synchronous REU engine (24-bit address, default 256 KiB, configurable), RAM round-trip/fill, range protection, busy/done/error, completion IRQ and bounded RTL regression. See firmware/REU.md. CPU bus grant/arbitration and source 3 integration not yet connected; VRAM DMA and firmware API follow. CI pending.

Phase 2 steps 2–3 candidate: separate falling-edge bus arbiter wired into both tops, REU BFC0–CF and IRQ source 3, CPU peripheral access suppressed during grant, RAM mux and reset write protection. Standalone REU CI 200 passed. Added arbiter timing regression; integrated CPU DMA runtime and physical validation pending. Fill currently also stalls CPU. Next: CPU-driven DEMO and integrated regression.

DEMO adds RA–RL (12 REU checks): register readback, capacity exponent 18–24, RAM-to-REU, REU-to-RAM, round trip, fill, 64 KiB crossing, invalid REU address, I/O and ROM rejection, CPU register/carry resume, delivered IRQ3, masked pending/W1C. Expected total 36. Uses scratch RAM A200/A300 and overwrites REU bytes 0–15 and FFF8–10007. Reset exits. CI and browser runtime pending; polling is bounded only while CPU runs, not if arbiter deadlocks.

Phase 2 main RAM DMA browser acceptance: user confirmed all 36 DEMO tests pass (including RA–RL), following diagnostic source commit 2ce86bc652b0c126e3dee97500a6703243bdcb8a. Physical FPGA runtime remains unverified. Next: asynchronous REU/VRAM DMA and independent REU fill, with display priority and CPU concurrency tests.

Phase 2 asynchronous fill: REU busy separated from main RAM request; command $82 runs without grant in both tops, with existing completion IRQ and busy write protection. RTL test verifies no main RAM request/write/grant during fill. DEMO RM checks CPU observes busy during 256-byte fill and then completion; expected total 37. CI/browser pending. REU↔VRAM DMA remains next; no new VRAM commands in this commit.

User confirmed DEMO 37/37 passed with asynchronous fill test RM. Browser acceptance recorded; physical FPGA runtime remains unverified. Next: independent VRAM DMA interface.

Phase 2 VRAM DMA candidate: commands $83 VRAM→REU and $84 REU→VRAM; BFC9 low two bits extend BFC2/3 to 18-bit VRAM address. Both video controllers arbitrate their existing CPU byte port, CPU data access wins, DMA wins over browser blitter, renderer uses separate fetch path. No main RAM grant for video DMA. Range validation rejects crossing VRAM end; synchronous read handshake and standalone round-trip/backpressure tests added. CI, integrated video arbitration tests, DEMO and physical FPGA validation pending. Concurrent writes to visible graphics can tear; no automatic vblank synchronization.

DEMO adds DA–DJ (10 VRAM DMA tests, expected total 47): high address register, VRAM→REU across 64 KiB, REU→VRAM, byte verification, both directions reject VRAM overflow, CPU observes busy during 256-byte reads/writes, full 256-byte data verification, CPU VRAM pointer/increment preservation, concurrent CPU VRAM writes/readback, IRQ3 completion. Destructive scratch VRAM $1FFF8–$20007, $30000–$300FF, $31000–$310FF, $32000–$3200F; REU $0200–$02FF. No palette/descriptor writes. CI/browser pending; physical FPGA unverified. Concurrent CPU access test does not measure renderer timing or blitter fairness.

Browser acceptance: user confirmed DEMO 47/47 passed. Added GRAPHICS/DMASHOW.bas, automatically included in preloaded FAT16 GRAPHICS directory. Four 256×240 8bpp images generated once in VRAM, saved by command $83 into four 64 KiB REU slots, then repeatedly displayed by command $84 (61440 bytes each). CPU updates palette entry 255 during DMA, polls completion and checks status; any key during playback exits and restores original palette/text mode. Destructive to REU $00000–$3EFFF (four slots, 4 KiB gaps) and visible bitmap. Requires 256 KiB REU, browser runtime and build validation pending; no vblank synchronization, so visible transfer sweep/tearing possible. Run CHDIR "GRAPHICS", LOAD "DMASHOW.BAS", RUN from root.

User confirmed GRAPHICS/DMASHOW.bas works in browser. Visual VRAM DMA acceptance complete alongside DEMO 47/47. Physical FPGA validation remains outstanding. Next: KERNAL DMA API.

BASIC DMA candidate: REUSAVE ram,reu,length; REULOAD reu,ram,length; REUVSAVE vram,reu,length; REUVLOAD reu,vram,length; REUFILL reu,length,value; REUWAIT; REUBUSY(), REUSTATUS(), REUSIZE(). Length 1–65536, hardware validates end addresses, busy start/error produces illegal quantity. VRAM/fill asynchronous, RAM stalls. Tokens DC–E4 appended. DMASHOW now uses native commands. CI and browser validation pending; standalone KERNAL API not yet implemented.

BASIC 146 / RTL 211 failed assembling new REU extensions: unsupported BRA and LDY/STY absolute,X addressing (STY absolute,X invalid). Replaced with JMP and accumulator/stack swap; rebuild pending.

BASIC 147 / RTL 212: evaluator branch range failures. Use inverted local branches plus JMP for FRM_VARIABLE and MIN; relocate KEYWORDS segment into fixed ROM and verify token ABI from fixed image. Rebuild pending.

BASIC 148 and RTL 213 passed CI. Added TESTS/REU.BAS (10 assertions: capacity, fill, VRAM roundtrip across REU 64K boundary, RAM roundtrip, cross-space copy, busy/wait/status, 65536-byte fill endpoint). Destructive scratch: REU 65528–65543 and 131072–196607, VRAM 196608–196623, RAM $BC00–$BC0F disk workspace; reset after testing. Browser acceptance pending. Direct SD-to-REU loading explicitly parked at user request; next after BASIC acceptance is standalone KERNAL DMA API, then graphics command processor.

2026-12-02: User confirmed TESTS/REU.BAS all 10 assertions pass in browser. Native BASIC REU regression accepted. Updated native-command DMASHOW visual acceptance not separately confirmed. Next: standalone KERNAL DMA API; direct SD-to-REU remains parked.

## Public KERNAL DMA API
Fixed entries $F012 START (A=0 RAM→REU, 1 REU→RAM, 2 fill, 3 VRAM→REU, 4 REU→VRAM; X/Y=descriptor pointer low/high), $F015 STATUS, $F018 WAIT, $F01B SIZE (A=capacity exponent, bytes=2^A). Descriptor in readable ordinary RAM: host address LMH (high zero for RAM, 0–3 for VRAM), REU address LMH, length LM (zero=65536), fill byte, IRQ enable bit0. Fill ignores host address but descriptor high must be 0–3. START returns A=status bits 0–2, carry set on hardware error, A=1/C set if already busy, A=$80/C set for invalid operation/high byte. STATUS/WAIT return A=status and C set on hardware error; WAIT spins until idle. START preserves caller interrupt mask and zero page $06–07; A/X/Y and other flags volatile. RAM transfers stall CPU, fill/VRAM asynchronous. No reentrancy: serialize DMA ownership across BASIC, application and IRQ handlers; do not call from IRQ. Caller must protect active code, stack and firmware workspace. IRQ source 3 optional. No timeout or cancellation. BASIC continues using existing register interface. DEMO adds KA–KF (53 total) covering fill, RAM readback, roundtrip, invalid operation, status/capacity, invalid RAM range. VRAM API-specific and busy-rejection tests still pending. SD-to-REU remains parked. CI/browser validation pending.

2026-12-02: User confirmed DEMO 53/53 pass, including KA–KF KERNAL DMA. Remaining API-specific VRAM and busy rejection coverage pending. Next graphics command processor; SD-to-REU parked. Physical FPGA validation pending.

2026-12-02: Build 152 user-confirmed 53/53. Added KG–KJ for public KERNAL VRAM DMA crossing 64K boundaries, full readback, busy rejection preserving configuration, and original fill endpoint verification. Expected DEMO 57/57; validation pending. No clock or hardware changes. SD-to-REU parked; physical FPGA validation outstanding.

2026-12-02: User confirmed DEMO 57/57 pass, including KG–KJ. Planned KERNAL DMA browser regression accepted. Next: graphics command processor and clock architecture review before implementation. Physical FPGA validation outstanding; SD-to-REU remains parked.

2026-12-02: Parameterized pixel timing with integer PIXEL_DIV clock enable. FPGA top default 4, browser top default 1 for capture compatibility; video modules default 1. CPU, REU, timers, SPI, VRAM CPU port and blitter continue on system clock. Raster/vblank events remain single system-cycle pulses. FPGA target 19.43 MHz system, 4.86 MHz pixel, 77.72 MHz renderer; phase-related clocks required. Timer/SPI wall-clock rates scale with system clock; firmware timing audit and physical constraints pending. Video RTL regression now exercises divider 4 and checks exact raster counter progression. Browser 57-test regression and CI pending; no claim of faster browser playback. SD-to-REU parked.

2026-12-02: GDC phase 1 browser RTL: separate mgk_gdc module, asynchronous inclusive Bresenham line on 256x240 8bpp surface. BF36 status busy/done/error bits 0/1/2, write bit0 START, bits1/2 W1C. BF37–3E X1,Y1,X2,Y2,color,base LMH. Coordinates unsigned 0–255; y>=240 skipped, entire surface must fit below sprite descriptors. CPU > REU > existing blitter > GDC priority, no CPU pointer mutation. Parameters latched at start; busy start sets sticky error without interrupting active line. RTL tests diagonal and reverse horizontal; clipping, contention, busy rejection, IRQ, BASIC/KERNAL integration and FPGA wiring pending. Fixed browser sprite processing to run once per raster position with divided pixel timing. CI pending; browser DEMO baseline 57/57. SD-to-REU parked.

2026-12-02: GDC line integrated into both tops (FPGA legacy video still lacks other extended registers). BF3F IRQ enable bit0 latched on START, completion pulse PIC source4. KERNAL F01E START X/Y pointer to nine bytes X1,Y1,X2,Y2,color,base LMH,IRQ enable; F021 WAIT, F024 STATUS return A bits0–2 and carry on error; START rejects busy A=1/C set, preserves interrupt mask and ZP06/07. BASIC LINE now synchronous hardware on $10000, existing coordinate validation retained. TESTS/GDC.BAS expects PASS9 FAIL0; GRAPHICS/GDC.BAS visual radial lines, key returns text. Standalone RTL checks stall, busy rejection, latched color, clipping, IRQ and invalid surface; existing video tests cover actual VRAM. CI/browser/physical acceptance pending; no polygon/rectangle commands yet. SD-to-REU parked.

2026-12-02: Browser reported cast 7/false to 31/true after GDC integration. Explicitly sized GDC register indexing, comparisons and doubled error arithmetic to avoid implicit integer casts. Browser retest pending; root cause not yet confirmed.

2026-12-02: Browser cast error persisted after explicit sizing. Replaced signed GDC Bresenham arithmetic with unsigned dual accumulators matching prior BASIC line algorithm; 9-bit sums prevent overflow. Browser and CI retest pending.

2026-12-02: User reports all tests pass after unsigned GDC accumulator fix b6c76bf. Browser compatibility accepted. Next: dedicated CPU-level GDC KERNAL/IRQ diagnostics, then rectangle fill and polygon commands. Physical FPGA validation outstanding; SD-to-REU parked.

2026-12-02: GDC incremental extension: BF36 START bit0 plus opcode bits5:3 (0 line,1 outline rectangle,2 filled rectangle,3 REU list). List pointer BF37–39, byte budget BF3A–3B (nonzero); records opcode 0–2 plus eight existing coordinate/color/base bytes, FF terminator. REU fetch stalls while DMA busy; out-of-capacity and exhausted budget error. Caller must not modify list during execution. Both tops wired. Existing tests adapted; new rectangle/list tests, polygon engine and CPU-level API diagnostics still pending. CI/browser acceptance pending. Physical REU read-port synthesis not validated.

2026-12-02: Added REU list polygon opcodes 4 outline,5 filled. Eight-byte header uses vertex count (3–16), three reserved bytes, color, base LMH, followed by count XY byte pairs. Unsigned per-pixel edge crossing parity supports concave polygons; boundary inclusion uses exact integer collinearity (not Bresenham outline). This is a brute-force prototype, not optimized scanline filling; full-screen scan per polygon. Added list RTL test and GRAPHICS/GDCLIST.BAS (destructive BC00 workspace/REU0). CI/browser validation pending; dedicated KERNAL diagnostics and efficient polygon rasterization remain outstanding.

### Planned math acceleration and 3D support
- Hardware signed/unsigned 16x16 multiplier with full 32-bit result; proposed unused BF B0–BF I/O block ($BFB0–$BFBF), final register ABI TBD. Fixed-point support via software result scaling; KERNAL API and regression tests required. Evaluate division/reciprocal acceleration separately.
- Firmware-generated sine lookup table: 256 or 1024 signed 16-bit entries, cosine via quarter-turn offset, ROM or RAM placement TBD. Consider reciprocal depth table for perspective projection. Document fixed-point formats and angle wrap.
- GDC performance work: Bresenham polygon outlines, efficient scanline polygon filling, fast framebuffer clear, vblank-synchronized page flip, XOR drawing; double-buffered vector/3D demo.
- User reports GDCLIST.BAS works in browser. Dedicated KERNAL diagnostics and comprehensive polygon/list regression remain outstanding. Math accelerator and tables are planned, not implemented.

2026-12-02: Polygon rasterizer revision: closed Bresenham edges for both polygon types; filled polygons compute one intersection per active edge per scanline, toggle a 256-bit crossing mask, then sweep parity across the row. Concave even-odd fill, clipped to visible rows, boundary drawn separately. Unsigned division/modulo currently combinational; FPGA timing/resource and browser compatibility pending. Existing command ABI retained. Dedicated KERNAL API extension and diagnostics still pending.

2026-12-02: KERNAL F027 GDC_SUBMIT A=0 line,1 rectangle,2 filled rectangle,3 REU list; XY points to existing nine-byte descriptor (list: pointer LMH, budget LM, three reserved bytes, IRQ enable). F01E remains line-only. Invalid opcode A=$80/C set, busy A=1/C set. Added DEMO GA rectangle/IRQ pending/readback and GB invalid opcode (59 expected total). CI and browser validation pending.

2026-12-02: 8bit Studio rejected 256-bit crossing mask (cannot load 32 bytes, >64 bits unsupported). Replaced with 32 independently addressed 8-bit words, byte-local toggle and per-row clear. Browser retest pending.

2026-12-02: User confirms DEMO 59/59 on browser after crossing-mask compatibility fix 45aa7de. GA/GB accepted. Optimized polygon visual demo and comprehensive concave polygon coverage not separately confirmed. Next: framebuffer clear, vblank page flip, XOR drawing.

2026-12-02: GDCLIST visual failed after 59/59. Demo used BC00 FAT workspace; move scratch to A000 (destructive, standalone demo), explicitly disable GDC IRQ and report DMA/GDC error; add BASIC pixel readback test LIST.BAS. Root cause not yet established. Browser retest required.

2026-12-02: User reports LIST/GDCLIST stalls on bitmap. LIST.BAS now runs in text mode, uses documented REUSTATUS() syntax, bounded polling, REU readback, stage/status messages, and pixel checks. Root cause pending browser output.

2026-12-02: LIST.BAS reaches GDC START after successful REU readback, then stalls. Replace asynchronous REU list memory read with registered request/valid byte handshake (one byte per two clocks), avoiding continuously evaluated large memory lookup. This is a suspected simulator compatibility fix, not confirmed root cause. Retest LIST.BAS and DEMO.

2026-12-02: Build 1.170 still stalls at GDC START. Add ISO.BAS with END-only, line-only and rectangle-only REU lists, explicit before/after start markers. No hardware changes in this diagnostic commit. Root cause unresolved.

2026-12-02: User confirms ISO.BAS END, LINE, RECT list tests pass. Extend ISO.BAS with separate small polygon outline and filled polygon tests to isolate polygon fetch/edge vs scanline stage. No hardware changes; root cause pending.

2026-12-02: ISO stalls at POLY OUTLINE. Remove continuously evaluated combinational division/modulo (previously active even during outline and vertex fetch); replace with clocked unsigned subtraction for active scanline edges only. Suspected simulator arithmetic issue; not confirmed. This divider is a correctness-first implementation, performance optimization pending. Retest ISO.

2026-12-02: ISO.BAS all five stages passed in browser after clocked divider change. Correct GDCLIST.BAS line 145 to use REUSTATUS() as required by BASIC. Full list pixel and visual acceptance pending.

2026-12-02: Filled polygons now use half-open scanline coverage (ceil intersections, left inclusive/right exclusive, top inclusive/bottom exclusive), no separate outline. Incremental per-edge X/remainder replaces per-row multiplication/division; shallow edges advance via bounded subtraction. Outline-only retains Bresenham. Browser acceptance and expanded regression pending. Frame management and math accelerator remain planned.

2026-12-02: Extend automated GDC list regression with exhaustive pixel assertions for triangle diagonal, two adjacent triangles partitioning a square, and a concave L clipped at bottom of display. CI/browser results pending.

## Affine texture engine (2026-12-31; V1 implementation 2027-01-01)

- Owner selected affine V1 following the emulator/FPGA workload checkpoint. List-only $07 implemented in C++ and both shared RTL video backends, with shared 35-case pixel/status oracle and original BASIC demo. Local C++ tests and typed demo pass. User macOS Icarus 13.0 / Verilator 5.054 at e6c95ca passed both 35-vector backends and the full shared RTL regression, and all CI gates including both guest differential jobs passed on that commit; differential qualification remains required for the updated demo. No physical board acceptance. See [affine engine specification](AFFINE.md).
- Milestone 1: asynchronous GDC affine blitter for large indexed bitmap objects and full-screen rotozoom, scaling/reflection/rotation/shear, programmable color key (no destination read), clipped destination and independent discard/clamp/wrap source modes, Q16.16 inverse mapping with incremental U/V and scanline origins. Start with VRAM-resident nearest-neighbor sampling; allocated GDC list record $07, existing command-list/IRQ/presentation API unchanged.
- Milestones 2 and initial 3 merged in PR #13: mode 3 scanline affine with VRAM table, atomic VBlank publication, split, sprite priority and independent board fetch port. GDC $08 textured triangles with signed XY, software gradients and single-owner shared edges; quad helper and ROAD.BAS/QUAD.BAS original demos, safe persistent installer. All four CI workflows passed at 3f178f6 before merge, including Linux/macOS RTL on both actual video backends. Combined PR #14 headless tests passed for V1 BASIC wrappers, all new device vectors and rendered demos. Physical timing/resource fit remains unmeasured; BOM unchanged. Next: UV-aware 3D scene commands, first-class BASIC device wrappers, projective mapping or subdivision, raycaster benchmark. No release/hardware commitment.
- Milestone 2: affine scanout background with per-line origins/horizontal steps for perspective-like road/floor effects and sprite layering; explicit prefetch, priority and renderer deadline handling. Milestone 3: affine textured triangles, a four-corner convex quadrilateral helper (piecewise affine first, projective homography/reciprocal or adaptive subdivision as a follow-on), textured polygons and UV-aware integration into existing autonomous 3D scene pipeline. True perspective-correct interpolation and per-pixel depth are not in V1.
- User demo review: fixed rectangle clipped rotated/sheared textures. Demo builder now derives complete bounds and verifies four unique corners of each panel. Existing persistent cards get an explicit locked staged guest SAVE/LOAD/RUN installer; new seed generation includes the BASIC file.
- Support an original grid-based first-person raycasting benchmark: CPU ray traversal and distance math, GDC textured vertical strips, transparent scaled billboards, software visibility clipping initially; optional 256-column wall-depth mask for billboard occlusion. Dedicated hardware raycasting is exploratory only. Include scaled roadside-object and rotating-object demos.
- Preserve prior MMIO/list opcodes, 64-sprite subsystem and renderer/DMA ordering; verify physical VRAM bandwidth/BRAM/clocking, visible-page tearing, back-buffer scheduling and deterministic emulator/RTL agreement. Fullscreen opaque 256x240 at 60 FPS requires at least 7.37 MB/s total texture reads/destination writes before contention and overhead; performance target is conditional. Phases 2/3 have no implementation or allocations yet; physical timing is unqualified.

## Deferred: raster display-list processor (Copper-style)

Approved for future development, not the immediate implementation queue. Keep independent of the GDC drawing command engine. Complete current rasterizer regression and frame-management/math work first.

- Palette-indexed border color (candidate $BFFE; final allocation pending), preserving 256x240 drawable area and true sync/blanking intervals. Verify browser capture and FPGA timing.
- REU-resident raster lists with bounded prefetch: WAIT Y, WAITXY X,Y, MOVE permitted register/value, PALETTE index/R/G/B, IRQ and END. Define deterministic timing and late-command behavior.
- Permit border, video mode, bitmap/tile/glyph/color-map bases, scrolling, palette, sprite enable/attributes and background enable changes. Whitelist registers; exclude arbitrary CPU I/O writes.
- Double-buffered list pointers committed at vblank; automatic per-frame restart and single-frame mode; bounded command budget, completion/error/missed-deadline status, IRQ integration.
- Define arbitration against REU DMA/GDC and FPGA scanline preparation deadlines; retain legacy split-screen compatibility. Consider atomic multi-byte register updates and sprite multiplexing timing.
- Document register map, binary format, KERNAL/BASIC interfaces, and add RTL and browser regressions for mixed modes, raster bars, palette changes, contention, malformed lists and frame restart.

Status: deferred design only; no hardware or firmware implementation authorized at this stage.

## Planned: zero-page virtual register ABI

Roadmap only; no immediate implementation.

- Reserve a contiguous 32-byte zero-page block for sixteen little-endian 16-bit virtual registers R0–R15. Audit BASIC, KERNAL and cc65 zero-page allocations before choosing a fixed absolute address; publish a definitive low-RAM ownership map including page 1 hardware stack and page 2 workspace.
- Proposed ABI: R0–R3 arguments/results (R0 primary, R1 secondary), R4–R7 caller-saved scratch, R8–R15 callee-saved. Support indirect pointers, paired 32-bit values and 24-bit REU/VRAM addresses (define padding and register-pair ordering).
- Keep the block available to BASIC-callable machine code as well as standalone native programs where feasible. Keep compiler-private cc65 zero-page workspace separate; provide symbolic definitions and assembly wrappers. Preserve existing KERNAL entry points and calling conventions.
- IRQ/NMI handlers preserve virtual registers they modify; future lightweight thread contexts save/restore the register block. Define reentrancy and ownership rules.
- Document ABI and linker reservations; test BASIC coexistence, native calls, register preservation, interrupts and far-memory operations before acceptance.

### Exploratory option: REU-backed stack frames (not approved for implementation)

Investigate a 65816-style macro-based calling convention for the 65C02: R00–R07 as parameter/result registers and R08–R15 as local registers, forming a resident zero-page frame backed by an REU stack. Consider 24-bit extended stack/frame pointers, DMA frame spill/restore, named PARAM/LOCAL and FRAME_ENTER/FRAME_LEAVE macros, and optional larger frame-relative local blocks. Define outgoing argument staging before overwriting caller parameters, return-value preservation, stack bounds, interrupt safety and DMA ownership. Ordinary JSR/RTS still use page 1 and limit call depth. Evaluate firmware-only implementation and overhead before considering hardware assistance; keep cc65 compatibility and future per-thread contexts in mind. This is an exploratory alternative to the proposed register ABI above, not a commitment or immediate work item.

## Planned: native binary programs and cc65 target support

Roadmap only; no immediate implementation.

- BASIC BLOAD, BSAVE and BRUN for native binary files on SD. Define syntax, explicit load/save addresses and lengths, optional executable header/load and entry addresses, bounds checking, protected memory exclusions, disk errors, and behavior on return to BASIC. Preserve existing BASIC LOAD/SAVE format and token IDs. Define a safe standalone execution mode for programs that overwrite BASIC workspace.
- Provide an MGK-1 cc65 target/profile: ca65/ld65 configuration for current RAM/ROM/I/O map, startup (crt0), stack/zero-page allocation, BSS initialization, executable packaging compatible with BLOAD/BRUN, and documented calling conventions. Include C headers for KERNAL, video/GDC, REU, IRQ, timers and disk; assembly wrappers and runtime/library integration for console and file I/O. Distinguish standalone RAM applications from ROM-bank builds and BASIC-callable routines.
- Supply reproducible cl65 or equivalent build commands, Makefile/example projects, a minimal hello-world and graphics/DMA demo, and CI compile/link plus emulator regression tests for binary round trips, invalid ranges, entry/return behavior and C runtime startup.
- Keep linker layout, reserved workspace, KERNAL ABI and `docs/BASIC.md`/`README.md` synchronized with the architecture; evaluate upstream cc65 target contribution after local support is stable.

2026-12-02: RTL CI blocked by outdated positional video testbench ports. Convert to named connections, tie unused DMA/list inputs low. Add BASIC triangle edge checks. CI acceptance pending.

Framebuffer management (implementation, validation pending): GDC opcode 6 CLEAR uses existing descriptor color/base, ignores coordinates, writes 61440 bytes asynchronously. F027 accepts A=6 (4/5 list-only). $BFFF write $80|page (0–2) queues aligned bitmap page at vblank; read bit7 pending, bit6 done, bit5 override, bits1:0 active page. Write $40 when idle restores legacy base immediately. Requests while pending ignored. Wait for GDC completion before requesting flip. $BFFE remains reserved for border. FPGA physical validation pending.

SD framebuffer smoke tests: GRAPHICS/CLEAR.BAS checks first/middle/last pixel and adjacent guard; GRAPHICS/FLIP.BAS checks two cleared pages and six vblank flip completions with bounded polling and visible color alternation. Placed in GRAPHICS because TESTS directory is at its single-cluster capacity. Validation pending.

GRAPHICS/POLYANI.BAS: rotating filled quadrilateral, REU list CLEAR + FILLPOLY + END, alternating bitmap pages 1/2 after GDC completion and vblank flip acknowledgement. Any key exits; bounded polling detects errors. BASIC trigonometry generates vertices; hardware math acceleration remains future work. Runtime validation pending.

Math accelerator BFB0–BFBF: operands A/B little endian offsets 0–3, product little endian 4–7, angle 8–9 (65536 units/turn, upper 8 bits used), signed Q8.8 sine/cosine offsets 10–13. Write offset14 command 0 unsigned multiply, 1 signed multiply, 2 trig; results latched on write clock. Read offset14 zero (no busy), offset15 capability 7. Q8.8 multiplication returns full Q16.16 product; caller shifts as needed. Both tops wired. Memory-mapped assembly interface; dedicated KERNAL wrappers and regression validation pending.

GRAPHICS/BENCH.BAS provides wall-clock comparison stages (100 BASIC trig pairs, 100 hardware trig pairs including register reads, 10 GDC clears); hardware cycle timing and native benchmark remain pending.

Benchmark cycle counter $BFE8–$BFEB: write zero to reset running 32-bit system-clock counter; write nonzero to latch snapshot; read four little-endian snapshot bytes. Wraps at 2^32 cycles. BENCH.BAS reports cycles and equivalent milliseconds at nominal 19.42992 MHz, including BASIC loop/register overhead, not host wall time. Both tops implemented; validation pending.



Integrated iterative divider commands 3/4/5, geometry.inc Q8.8 math helpers, DIVHW.BAS regression. SD builder now chains directory clusters. Full 3D geometry and stage profiling still pending.


Temporary native/replay benchmarks retired; MODE accepts only 0–2, bank 6 reserved again. BFEC pixel divider and BFE8–EB cycle counter retained. Geometry library adds checked signed Q8.8 projection component and translation; full transforms, clipping, culling and sorting pending.

GRAPHICS/CUBE.BAS: reference solid cube demo using BASIC floating-point Y/X rotations, camera translation, perspective projection, projected winding culling, descending face depth sort, REU GDC filled polygons and double buffering. Camera depth fixed at 5 with unit cube so near plane never crossed; clipping and native 3-axis library still outstanding. Demo uses A000 scratch and REU offset zero. Runtime validation pending.


## Planned: selectable CPU clock and graphics timing calibration (2026-12-03)

- Default 6502 speed to 8 MHz; add a software-selectable I/O register for 1, 2, 4, or 8 MHz. Register address and encoding TBD.
- Keep graphics, video timing and DMA clocks independent of CPU speed; prefer a CPU clock enable and safe switching at a bus-cycle boundary.
- Compare visible animation updates, simulated cycle counts and host wall-clock time at each speed to investigate discrepancies between reported and observed frame rates.
- Specification only; implementation and validation pending.

CPU speed control: $BFED read/write literal 1,2,4,8 MHz; reset 8; other writes ignored. Fractional RDY cycle enables at nominal system rate 4857480*PIXEL_DIV; browser divider now 2 (9.71496 MHz system), FPGA remains 4 (19.42992 MHz). CPU bus strobes gated with same enable; DMA, video, timers, SPI and cycle counter remain system-clocked. Rates are average cycle throughput before DMA stalls, not uniform physical clock periods. Physical timing closure and browser validation pending. GRAPHICS/CPUSPD.BAS checks readback and invalid writes; RTL cpu_speed_tb checks enable counts.

CPU speed regression wired into RTL CI before top-level compilation.

KERNAL boot explicitly writes 8 to $BFED before peripheral initialization, restoring 8 MHz even when entered without a hardware reset. Ordinary BASIC warm entry does not change the selected speed. Firmware build and boot validation pending.

CPU speed decoder uses an explicit combinational case statement to avoid ambiguous decimal literal/question-mark tokenization in browser Verilator. Clock rates and register behavior unchanged; browser compilation validation pending.

Browser rendering regression: restore PIXEL_DIV=1 for one-pixel-per-clock capture. Browser CPU enable uses an 8 MHz virtual reference (1/8, 1/4, 1/2, full system-cycle throughput); FPGA timing unchanged. Browser raster-relative CPU throughput and nominal benchmark timing are not hardware-equivalent; browser visual validation pending.

CUBE.BAS optimization: precompute 524 sets of four trig values at startup; animation uses indexed lookups. Clear each backbuffer fully on its first use, then use GDC filled rectangle opcode 2 over inclusive x=74..182, y=66..174 (conservative projected cube envelope, 11881 pixels versus 61440). No RTL change. SD image rebuild and browser performance validation pending.

GDC standalone regression: allow SETUP to complete before asserting invalid-surface status; preserve expected error and done bits. CI rerun pending; no RTL change.

CUBE.BAS remains in text mode during trig table initialization, prints progress every 64 entries and completion, then enters bitmap mode. SD image regeneration via firmware CI; browser validation pending.


Native executable format revision: BASIC upper boundary restored to $BB00 (no permanent reservation). MGK1 header: magic, load address, entry address, payload length, flags (all four fields little-endian 16-bit, flags zero). BLOAD/BRUN take filename only; BSAVE filename,address,length writes header with entry=load. Load/save require current free BASIC heap gap (STREND..FRETOP); loaded bytes are not reserved against subsequent BASIC allocations. BRUN calls entry immediately, RTS returns; native code must preserve BASIC state. CUBE.PRG replaces CUBE.BIN on SD. Raw binary override and standalone flags deferred. CI/browser validation pending.

Approved native execution policy (supersedes free-heap-only design): applications may reclaim BASIC RAM $0301–$BAFF without permanent reservation. Returning via RTS requires preserving BASIC state; destructive applications must invoke firmware boot instead (document and verify stable boot entry and initialization semantics). Protect firmware workspace and I/O. Implementation pending: safe destructive BRUN transfer and BLOAD return semantics; do not simply overwrite live interpreter state and resume it.

Fix SD executable loader branch range reported by CI at sd.s:814; rebuild pending.

Build 206 passed SD firmware assembly but failed native cube branch range. Use long branches for distant loop/exit/key targets; CI pending.

Add GRAPHICS/CUBELIVE.PRG alongside CUBE.PRG: native Q5 two-axis rotation, perspective projection, convex face culling from transformed normals, per-frame GDC list construction, REU DMA and page flips. Only sine table precomputed. No permanent BASIC RAM reservation. CI and simulator verification pending.

MPU API extension: $F02A MATH_EXEC takes A=command (0 unsigned 16x16, 1 signed 16x16, 2 Q8.8 sine/cosine, 3 unsigned Q8.8 divide, 4 signed Q8.8 divide, 5 reciprocal, 6 unsigned 32/16, 7 signed 32/16). Operands BFB0–3, wide numerator high word BFB8–9; quotient/product BFB4–7, wide remainder BFBA–BB (aliases sine until next command). Signed division truncates toward zero, remainder sign follows dividend; zero divisor and INT32_MIN/-1 error. $F02D MATH_TRIG A=phase byte, returns A/X sine low/high, cosine BFBC–BD. Carry set on error/busy; MATH_EXEC returns status A and preserves X/Y. Serialize MPU ownership, including IRQs; no IRQ use. Existing commands preserved; capability $7F. 3D transform API planned, not yet implemented. CI and physical validation pending.

CUBELIVE.PRG now calls F02D hardware trig and F02A signed multiply/wide divide for every frame; private sine table and software multiply/divide removed. Q5 geometry retained for comparison; math errors unwind frame stack and exit. CI/browser timing pending.

Phase 1: math_tb regression covers 16 arithmetic cases and all 256 trig phases; RTL CI runs it. GRAPHICS/MATHBEN.PRG measures 256 native KERNAL calls per stage (M signed multiply, D signed wide divide, T trig pair), prints latched 32-bit system cycles in hex, including operand setup/loop/API overhead but excluding output. ! indicates API error. Browser and CI execution pending; no wall-clock FPS claim.

3D API initial slice: F030 GEO_ROTATE and F033 GEO_PROJECT, XY points to writable 24-byte descriptor: signed Q8.8 XYZ words offsets 0,2,4; Y/X/Z phase bytes 6,7,8; unsigned integer focal length 9; signed integer projected offsets words 10,12; scratch 14–23. Rotate in place Y then X then Z, Q8.8 products truncate by arithmetic shift, wrap on overflow; projection requires positive depth, returns integer offsets without screen center. Caller owns MPU and descriptor; ZP06/07 preserved; A/X/Y volatile, carry on invalid depth or math error. CUBELIVE uses both entries per vertex, retaining existing face culling and GDC list. Matrix, vector, clipping and bulk APIs remain pending; CI and browser verification pending.

3D extended descriptor (55 bytes minimum): matrix columns Q8.8 at 24..41, second vector 42..47, output 48..53, count 54, packed vertices from 55 (up to 33). F036 builds matrix once from phases, preserves input XYZ; F039 transforms XYZ in place; F03C dot result at 48; F03F cross result at 48..53; F042 bulk transforms packed XYZ in place; F045 classifies segment endpoints against positive near depth at 48, mask at 50. Arithmetic wraps, caller limits ranges. Cube now builds matrix once per frame. Near-plane intersection generation, full clipping, checked wide accumulation and dedicated 3D execution regression remain outstanding. CI/browser pending.

GEOTEST.PRG native smoke regression added for identity matrix, dot, cross, quarter-turn matrix transform, projection, bulk and near-plane classification. Prints P or F. Execution pending. Full near-plane intersection/clipping remains pending.

Regression: user reports no cube after shared geometry migration. Restore CUBELIVE source from 92b090d (hardware MPU via KERNAL, Q5); retain experimental matrix consumer in cube_matrix.s, not built into SD. Phase 3 reopened until GEOTEST and matrix demo pass. Browser validation pending.

GEOTEST stall: fixed geo_copyword to preserve X and return source-high Y, as required by matrix and bulk copy loops; prior routine returned destination Y and could loop indefinitely. GEOTEST now prints numbered stages before calls. Browser validation pending.

GEOTEST 1F: matrix builder restore loop CPY #6 overwrote success carry, always reporting error. Preserve carry across comparison. Test now distinguishes matrix API carry error C from value mismatch F. Execution pending.

2026-12-04: User confirmed GEOTEST.PRG fully passed after carry preservation fix 1f97eb3. Simulator smoke regression passes all eight stages. Preserve working CUBELIVE baseline; next validate matrix cube separately before replacing it. Full clipping and wide accumulation remain pending.

Package experimental matrix cube as GRAPHICS/CUBEMAT.PRG alongside unchanged CUBELIVE.PRG. Uses F036 once per frame, F039/F033 per vertex; prints ! on geometry error. GEOTEST passed per user; matrix animation and build pending verification.

CUBEMAT rotation controls: default phase increment 2 per frame, +/- (also =) adjust 1..16, 0 toggles pause, R resets speed and resumes, Q/Esc exits. CUBELIVE unchanged. Build and keyboard verification pending.

Phase 4.1: matrix transform and dot product now accumulate full signed 16x16 products in a 40-bit descriptor scratch accumulator (19..23), then truncate once to Q8.8. Existing wrap semantics retained; checked overflow, cross-product wide accumulation and remaining phase 4 tasks pending. Correct GDC invalid-surface test to expect error-only status 4, one IRQ and no additional pixels. CI and native validation pending. Phase 5 target: autonomous REU scene descriptor, mesh/instance/camera/material/light records, geometry processor emits GDC list, optional render chaining/page flip; specification only.

Phase 4/5 presentation requirement: user prioritizes consistent frame pacing over peak throughput. Target fixed 30 FPS on 60 Hz raster (present every second VBlank), with frame-based simulation updates tied to scheduled presentation, no early flips, and missed-deadline tracking. Prefer stable lower cadence if rendering cannot meet deadline. Implement and validate in matrix/multi-object demos; eventual scene processor should support scheduled presentation. Specification only.

CUBEMAT prototype: asynchronous GDC submission, keyboard processing during render, VBlank pending polling with sprite IRQ source temporarily disabled/restored, target two refreshes per presentation, skip missed slots and count misses (8-bit internal). Sticky VBlank can coalesce during CPU/DMA stalls; strict cadence requires hardware frame counter/scheduled flip. Build and visual validation pending. Phase 4/5 remain open.

Hardware presentation scheduler initial slice: BF40 interval 1..4 (reset 1; writes accepted only with no pending flip; rephase and reset missed count); BF41 write snapshots counters, read phase; BF42–45 latched 32-bit VBlank count, BF46–49 latched 32-bit empty scheduled slots (interval>1). Existing BFFF ready-page request is presented only at scheduled VBlank. Both video variants and top decoders updated. CUBEMAT selects interval 2, polls GDC while processing input, queues only completed frames, restores interval 1 on exit. Automatic GDC completion chaining, presentation IRQ, RTL regression and simulator validation pending. Empty slots include idle time; not exclusively render overruns.

CUBEMAT: keys 1–4 select hardware presentation interval (60/30/20/15 FPS at 60 Hz); ignore repeated selection to avoid rephasing. Existing rotation controls unchanged; angle increment remains per presented frame. Build and keyboard validation pending.

MULTICUB.PRG initial stress test: 1–32 independently phase-offset cubes on fixed grid, live matrix geometry or G fixed preprojected geometry, shared REU list/full-screen clear, [ ] count, 1–4 FPS, B 30-frame-per-count automatic sweep at 30 FPS, Q exit prints hex N object count/F presented/M missed slots. Fixed cached pose is a raster workload proxy, not identical animated geometry. On-screen timing breakdown and exact matched replay remain pending. Build and visual validation pending.

Phase 4 arithmetic increment: cross products now subtract full signed 32-bit products in the existing 40-bit accumulator before truncation; projection rejects quotients outside signed 16-bit range. Cross output still wraps; checked matrix/dot/cross overflow, clipping and profiling remain pending. Firmware build and native regression pending.

Phase 4 checked matrix/dot/cross results: reject signed Q8.8 overflow with carry; bulk stops at first failed vertex (earlier vertices remain transformed). Fix three projection branch-range failures from CI 227/292 using JMP or inverse branch plus JMP. Build/runtime validation pending; clipping and profiling outstanding.

Phase 4 clipping increment: F045 generates near-plane intersection for crossing segments, retaining classification mask and using unsigned wide interpolation. Full polygon clipping/culling/sorting and dedicated tests remain pending. CI validation pending.

Phase 4 polygon pipeline prototype in CUBEMAT: camera-space convex quad clipping against z=1 via F045, projected signed shoelace backface rejection, variable vertex GDC records. Offscreen polygons rejected (not viewport clipped); fixed cube distance means near-plane crossings require dedicated test. Existing MULTICUB unchanged. CI and visual validation pending; reusable KERNAL polygon API and depth sorting remain outstanding.

Phase 4 depth sorting prototype: CUBEMAT sorts six face indices by signed 24-bit sum of camera-space Z (equivalent to mean for quads), stable far-to-near, before clipping/culling and GDC emission. User confirmed previous clipping/culling cube runs. Sorting is per cube, not global scene sorting; clipped mean depths and intersecting polygons not handled. CI/runtime validation pending.

Phase 4 object transform prototype: CUBEMAT applies checked uniform Q8.8 scale before rotation and checked XYZ translation after rotation; position defaults (0,0,5), scale 1. A/D/W/S move X/Y within +/-2, Z/X scale 0.25..2, R resets position and scale. Full-page clear avoids trails. Previous depth-sort CI passed. New CI/runtime validation pending; reusable KERNAL API and independent camera transform still outstanding.

Phase 4 GDC optimization: filled polygons track min/max X during vertex fetch and scan only that inclusive range on each scanline, preserving existing parity and half-open Y rules. User confirmed translation/scale demo works. RTL regression and measured performance pending; no claim of FPS improvement yet.

Phase 4 profiling: MULTICUB reports last fully presented frame count/mode (P), and 32-bit hex system-cycle durations G geometry/list generation, D DMA setup/transfer, R GDC setup/render/poll, W presentation wait. Includes measurement overhead; cached pose differs from live. CI/runtime pending. User confirmed object transform demo works.

Phase 4 profiling confirmed by user: 4 live cubes G=0x2BC61 D=0x203 R=0xF876 W=0x13872; 5 cached G=0x4D75 D=0x2CF R=0xFA4B W=0x12C40. Different poses/counts; not controlled comparison. Phase 4 demo prototypes validated in part; reusable polygon API and dedicated clipping tests remain open. Phase 5.1 begins with standalone geometry_accel.v: latched column-major Q8.8 matrix, XYZ and translation, 40-bit MAC, checked final result, nine MAC clocks, atomic output, standalone regression in CI. Not yet wired to REU or CPU. See GRAPHICS/geometry_api.md. Future world-space textured flats (billboard/oriented/ground) proposed, separate from HUD sprites.

Phase 5.1 bulk controller added: geometry_bulk.v streams packed six-byte XYZ records over a byte request/ready/fault bus, supports disjoint or identical source/destination, validates ranges and overlap, reports completed vertices and stops on error. Standalone controller only; REU arbitration/MMIO wiring and regression still required. Phase 4 reusable API remains open.

Phase 5.1 REU memory-port integration: geometry bulk engine has a dedicated byte-wide REU memory port with ready/fault handshake. REU grants geometry accesses only while its DMA engine is idle. Bulk controller inserts request-low gaps between byte transactions. Both simulator and FPGA top instantiate engine, currently start tied inactive pending CPU register map. Dedicated end-to-end REU/bulk regression and CI build pending.

Phase 5 integration work: standalone geometry regression exposed unsigned shifted-result comparison; result now declared signed. Bulk controller regression added for disjoint buffers, in-place operation and overlap rejection. REU descriptor-command integration is the next step. CI pending.

Phase 5 REU integration: geometry descriptor command registers $BFC D/E/F, 18-bit descriptor pointer, write bit7 of F starts a 32-byte descriptor fetch from REU memory. Descriptor fields: source24,destination24,count16,matrix144,translation48. Bulk engine arbitrates REU internal memory while ordinary DMA idle. Status register 0 includes geometry busy/done/error. REU regression now exercises one identity vertex end-to-end. CI pending.

Phase 5 REU integration: descriptor command at $BFC D/E/F, 18-bit descriptor pointer; bit7 of F starts a 32-byte descriptor fetch. Fields: source24,destination24,count16,matrix144,translation48. Bulk engine uses REU internal memory byte port while ordinary DMA idle. Status at register 0 includes geometry busy/done/error. REU end-to-end regression added. Standalone MAC signed-range check fixed. CI pending.

### Phase 5.2 perspective projection
- Added standalone iterative perspective projector for camera-space Q8.8 XYZ.
- Computes screen-center + (X or Y × focal length) / Z, preserves depth, rejects near-plane and overflow cases.
- Standalone regression added; bulk geometry pipeline and GDC-list integration still pending.

Phase 5.2 integration: optional 40-byte REU descriptor (BFCF bit6 with bit7 start) chains MAC and iterative projection. Existing 32-byte transform-only ABI preserved. Screen X/Y changed to signed integer pixels to accommodate the full 256x240 viewport; Z remains Q8.8. Camera parameters latched, near-plane equality accepted. Bulk projection regression added; CI and end-to-end extended descriptor validation pending. Polygon clipping must precede projection for crossing faces.

Projection regression fix: explicitly truncate negative coordinate magnitude to 16 bits before widening for multiplication; prevents expression-context widening of two's-complement negation. Added mixed-sign and minimum-coordinate tests. CI pending.

Phase 5.2 follow-up: prior projection and bulk regressions passed RTL CI on b6c2d07. Added extended descriptor end-to-end RAM DMA/MMIO regression with two signed vertices, status acknowledgement, descriptor bounds and CPU/VRAM bus isolation checks. Fixed REU RAM request to depend on ordinary DMA state rather than combined geometry busy; clear stale geometry/DMA completion flags on new commands and W1C. New CI pending.

Phase 5.3 initial slice: standalone convex near-plane polygon clipper (3–16 input vertices, up to 17 output), signed Q8.8 intersections via iterative division, inclusive near plane, zero output for fully outside. Prior REU projected DMA CI passed f38cb4b. Clipper regression added; CI pending. Polygon descriptor, REU integration and projection chaining remain open.

Phase 5.3 polygon pipeline: standalone geometry_polygon.v chains existing MAC, convex near-plane clipper and perspective projector. Latches inputs, preserves winding, discards fewer than three clipped vertices, publishes atomic projected polygon. Prior clipper RTL and firmware CI passed cab5ea7. New combined regression covers crossing, translation, invisible and invalid polygons; CI pending. REU polygon descriptor and culling still open.

Phase 5.3 REU polygon integration: BFCF bit5 selects single convex polygon using existing 40-byte descriptor, count 3–16. Output count byte followed by up to 17 projected XYZ records; reserve 103 bytes. Source fully buffered before output, range checked, CPU bus remains free. Combined standalone polygon CI passed cee1219. New MMIO regression and invalid-count test added; CI pending. Culling, viewport clipping and GDC generation remain open.

Phase 5.4: optional hardware backface culling integrated into polygon pipeline and REU command (BFCF bit4 with polygon bit5). Signed 40-bit shoelace accumulation, one edge per clock, negative screen winding visible, zero/positive discarded. Default A0 remains double-sided; B0 enables culling. Standalone and REU tests added. Prior REU polygon CI passed e67a194; new CI pending. Viewport clipping next.

Phase 5.5 initial slice: standalone four-plane viewport clipper, reuses iterative edge interpolation with signed screen XY and Q8.8 depth. Supports up to 17 input and 21 output vertices, clips to inclusive 0..255 and 0..239. Prior culling CI passed 33ef8ae. New regression pending; integration and GDC 16-vertex limit handling remain open.

Phase 5.5 REU viewport integration: BFCF bit3 enables four-plane clipping after polygon processing; A8 double-sided, B8 culled. Destination reserve 127 bytes for up to 21 vertices. Existing A0/B0 retain 103-byte capacity. Standalone viewport CI passed b8bf9e9; new integration regression pending.

Phase 5.6 initial GDC generation: REU polygon bit2 emits terminated filled-polygon list, forces viewport clipping, extends descriptor to 44 bytes (color and 24-bit VRAM base), splits >16 vertices into two convex pieces sharing diagonal 0–15. Prior viewport integration CI passed c0a09a1. New header/cull regression pending; oversized split and actual rasterizer end-to-end tests outstanding. Scene-level list assembly remains open.

Scene assembly initial slice: E C / F C (hex EC/FC) REU commands accept persistent flat face records (98 bytes each, count/color/96 XYZ bytes), shared camera matrix and translation, up to 256 faces. Generates clear + concatenated GDC polygons + FF. Input order preserved; no depth sorting or lighting yet. Output reserve 64*N+10, disjoint input/output. Prior GDC command CI passed 6ac5392. Scene regression pending.

Hardware scene depth ordering: EC/FC now stable far-to-near by maximum camera-space vertex depth (wide matrix row dot product, common translation omitted); E4/F4 retain input order. Prepass and selection scan up to 256 faces. Painter approximation, not Z-buffer; intersecting polygons not resolved. Prior scene CI passed 9222ca4. New sort regression pending; FPGA timing unverified.

Optional flat lighting: scene descriptor byte43 bit7 enables four-entry palette ramps (color high six bits material, low two shade). World-space directional light toward -Z, first three vertices cross product, L1-normalized quantized intensity. Fixed-color mode unchanged. Prior sorting CI passed 3522192; new lighting regression pending. Collinear first three vertices produce ambient shade; configurable lights and true Euclidean normalization remain future work.

Object-local transform initial slice: scene descriptor byte43 bit6 selects 122-byte face records, appending 24-byte Q8.8 matrix/translation to existing 98 bytes. Hardware transforms vertices to world space before depth sorting, lighting and camera projection. Per-face transform duplicated, not shared indexed mesh instances. Lighting CI failed bright shade expectation: angled triangle has L1 intensity 1/3, expected shade1 rather than 3; corrected regression. New CI pending.

Object-local regression correction: reset projection center X to 128 before testing +1 world X translation; previous viewport test left center at 220, placing the entire translated triangle outside the viewport. RTL CI failed object list assertion; firmware passed. Revalidation pending before autonomous GDC integration.

Autonomous rasterization initial integration: scene descriptor byte43 bit5 requests automatic GDC execution. REU holds busy through GDC completion, supplies exact list length and allows GDC fetch during owned rasterization. Both tops wired. Prior object regression CI passed d58694d. New integration CI pending; dedicated end-to-end handshake regression and presentation still outstanding.

Automatic scheduled presentation: descriptor byte43 bit4 requests page flip after automatic GDC success (bit5 required). Aligned pages 0..2 only; active page rejected. REU busy extends through scheduled flip. Updated positional testbench ports after prior RTL elaboration failure; firmware passed. New CI and dedicated handshake/presentation tests pending.

CAMERA.PRG initial demo: six stationary cube faces uploaded once, camera yaw/elevation matrix updated per frame, distance adjustable, autonomous sorted/cull rasterization and scheduled flip on pages 1/2 at interval2. Keys +/- speed, 0 pause, W/S elevation, Z/X distance, R reset, Q/Esc exit. Fixed colors for visibility. Corrected prior REU positional testbench port count. Build and visual/runtime validation pending; 30 FPS target not measured.

CAMERA.PRG CI 269/334 failed ca65 relative branch range checks; converted named conditional branches to longbranch macros. Rebuild pending.

Browser compiler compatibility: viewport_clip wide buffer zero assignments explicitly sized and initial vertex copy split into slices after 8-bit Workshop reported extends width 1024 != 32. Browser verification pending.

8-bit Workshop still reported viewport_clip line30 extends width 1024 !=32 after wide slice fix. Replace all procedural wide buffer assignments in viewport_clip with individual 48-bit vertex assignments, preserving packed interface. Browser validation pending.

Viewport browser compatibility: replace wide procedural storage in viewport_clip with generated independent 16-bit XYZ and result registers. Packed ports remain for ABI compatibility; viewport_edge and upstream packed storage may still require conversion if browser rejects them. CI and browser validation pending.

Browser viewport_edge line34 width64!=32: interpolation final addition reduced to 16-bit modular arithmetic in viewport_edge and geometry_clip. Only low16 bits were consumed; valid intersection lies between signed16 endpoints, so this is equivalent. CI/browser validation pending.

### Parked optimization option — VDC transaction boundary (2026-12-16)

**Pending evaluation only; not approved for RTL implementation.** Profile and investigate explicit CPU/VDC simulation partitioning using the existing interface first. Verilator automatic multithreading previously performed worse as thread count increased. The CPU accesses VDC registers, not VRAM directly; VDC owns VRAM and arbitrates CPU, DMA, GDC and blitter accesses. Existing CPU data-port accesses have priority and commit directly; there is no pending CPU write latch or VDC backpressure into CPU RDY.

If profiling or hardware timing warrants it, consider a single-entry posted VRAM write latch (capture 18-bit address and 8-bit data at acceptance, commit when the VDC port is available). Stall only a subsequent write that encounters an occupied latch; never drop accepted writes, and advance the pointer exactly once per accepted transaction. No multi-entry FIFO: DMA is the intended bulk-transfer path, GDC/blitter for drawing, raw byte access for small updates. Consider WRITE_READY/WRITE_EMPTY and READ_READY status for explicit software synchronization; define coherent-read guarantees, autonomous writers, ordering, reset and clock-domain crossing before implementation. Do not silently change existing firmware-visible read semantics.

For an explicitly partitioned simulator, retain RTL models where practical and synchronize at timestamped interface transactions, DMA/list handshakes, interrupt events and other cross-domain dependencies, with conservative simulated-time bounds rather than a barrier at every clock edge. Preserve observable timing, arbitration and raster effects; compare against the existing monolithic model and benchmark before adopting. Hardware latch changes may be unnecessary for simulation partitioning. No implementation or ABI changes authorized by this note.

## Wide bus performance checkpoint
Retain native wide GDC crossing bitmap and viewport storage (496f54b, 8eb37be). Controlled matrix Release/PGO cycles/s: baseline 434672/910448; GDC 434451/877833; viewport 453168/875575; both 470015/828204. All raster counters identical; functional equivalence and FPGA synthesis pending. Prefer architecture clarity over idle PGO regression. Next profile idle engine overhead with native/profile-native.sh. Future benchmark scripts must automatically save results separately from build logs, record commit/compiler/configuration, and report log locations on failure.

## Native release performance policy

Use one Verilator model thread by default. The NUMA-local thread matrix at 7186d4c measured Release/PGO cycles per second: 1: 590965/1216210; 2: 427795/833104; 4: 317462/506103; 8: 203076/270201; 16: 58504.5/76696.6. All runs matched raster sync counts. Prefer GCC PGO for native release builds; use native/build-pgo.sh headless or sdl, with separate representative training for each executable. Preserve known-good optimized binaries outside rebuild directories, and record source revision, compiler/Verilator versions, ROM inputs and build settings. Retrain after RTL or toolchain changes; do not reuse stale profiles. Benchmark both idle and active graphics workloads before promoting a new release; active workload baseline and full functional regression remain pending. Keep ordinary Release builds for development. Continue publishing benchmark results at build/results.txt.

## FPGA capacity and cost tracking (owner requirement, 2027-01-01)

Use Sipeed Tang Mega 138K non-Pro SoM (GW5AST-LV138PG484A, prefer verified C silicon) as the provisional synthesis and cost baseline, superseding the older Artix-7-first assumption. See [carrier feasibility](../hardware/carrier-rev-a/FEASIBILITY.md) and [BOM](../hardware/carrier-rev-a/BOM-preliminary.csv). Baseline planning allowances: $120 module, $316.70 assembled mainboard prototype cash outlay, $448.70 complete prototype including freight before tax/tariffs. No purchase or final selection authorized.

Establish reproducible synthesis and place-and-route reporting before FPU implementation when practical; no synthesis run required for this documentation milestone. Record commit, exact part/revision, tool/version, configuration, clocks/constraints, LUTs, FFs, BRAM blocks/bits, DSPs, I/O/banks, PLL/clock resources, routing success, WNS/TNS and unconstrained paths, with used/available/percent, previous milestone delta and remaining headroom. Archive raw reports and machine-readable history; publish a compact summary at every significant RTL milestone, including subsystem attribution where tools permit. Track projected demand separately from measured utilization; missing reports are UNKNOWN, never zero. Include DDR controller, HDMI scan conversion and planned FPU in forecasts; compare like-for-like builds.

Target >=20% headroom per resource where practical. Warn at >=80%, escalate at >=90%, and flag failed fit, routing or timing closure immediately regardless of utilization. Review optimization/memory mapping and credible planned growth before recommending a larger module. Notify owner explicitly when current target is no longer viable or an upgrade is recommended, with limiting resource, evidence, alternatives, old/new module price, incremental carrier redesign/power/cooling/memory/assembly costs, revised full-system and prototype BOM totals and dated sources. Existing Artix alternatives are not assumed to be larger in every resource or pin compatible. Do not change baseline, purchase hardware, or remove guest features without owner approval. Report cost deltas at every hardware milestone, even if unchanged. Until synthesis is available report utilization as unmeasured. This is a standing development reporting requirement, not autonomous background monitoring.
