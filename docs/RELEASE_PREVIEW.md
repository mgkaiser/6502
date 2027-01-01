# MGK-1 community preview (software-first, deferred)

**Status: ON HOLD by owner decision, 2027-01-01.** This is a future checklist,
not the current development milestone. Do not prepare or publish a preview,
create release tags, solicit public feedback, change visibility, or commit to
hardware until the owner explicitly resumes this plan. Internal project work
and simulation qualification continue; see [project state](PROJECT_STATE.md).

## Objective

Make MGK-1 accessible to retrocomputer developers, BASIC/assembly programmers,
FPGA enthusiasts and game/demo authors **before committing to physical hardware**.
The first public preview is a usable simulated computer and an invitation to
review the architecture, not a claim of a production-ready board. Do not order
the FPGA module, fabricate a carrier or order a case for this milestone.

Use a clearly labeled preview tag (proposed: `preview-1`); keep the existing
firmware build numbering. Actual publication and repository visibility changes
require the owner's approval after the release checklist is reviewed.

## Release gates

| Gate | Acceptance |
|---|---|
| One coherent source tree | Build from a clean checkout of main; ROM/SD fixture, emulator, native Verilator reference, FPGA top, programmer reference and tests use the same documented guest ABI. Preserve known timing differences. |
| Usable emulator | Native macOS and Linux startup, keyboard, stable display modes, BASIC prompt, sprites, math/geometry demos and SD save/load. Linux SDL CI and Apple Silicon host evidence are already available; rerun on the release candidate. |
| Portable install | Tested quick start with few dependencies, source archive and convenient packaged emulator for supported hosts where redistribution permits. Verify clean-machine startup; Windows/WSL2 is optional and must be labeled tested or untested. No FPGA toolchain needed for ordinary emulator users. |
| Existing capability qualification | All four CI gates green: emulator, shared/FPGA RTL, emulator↔native differential, firmware. Retain byte-identical indexed frame/list and SD comparisons. Require the separate board-facing Verilator firmware job (`bash native/fpga-test.sh`) to boot original BASIC through the external SPI pins, accept keyboard commands, save/reopen/delete and exercise the existing graphics workloads against the common emulator oracle. If that qualification is blocked, explicitly disclose the gap and obtain owner approval before releasing an emulator-only preview. |
| Learnability | Plain-language quick start, controls, sample BASIC and ca65 programs, directory navigation (CHDIR "GRAPHICS"), demo instructions and screenshots; canonical memory/zero-page/I/O/VRAM/KERNAL reference and [living BASIC language manual](BASIC.md) covering every implemented token and extension. Document the BASIC and assembly build paths, SD persistence, and safe isolated tests. |
| Release hygiene | Versioned artifacts tied to a tested commit, consistent generated ROM/SD inputs, basic install/smoke checks, checksums, known issues, no personal SD data, credentials or local-home paths. Explain how to report OS/version, build, reproduction steps, screenshots and `build/results.txt`. |
| Licensing and provenance | Verify permission to distribute all source, generated firmware, upstream BASIC components, CPU core, fonts, examples, SD assets and packaged dependencies. Establish the project's license and third-party notices before publishing; do not assume that repository access or upstream availability grants redistribution permission. Owner selects the project license after review. If rights are unclear, omit affected artifacts or use separately permitted build inputs. |

## Qualification checkpoint — 2027-01-01

**Existing feature simulation qualification: passed at e954723.** The
user's native macOS FPGA-top log and the
[Linux native + board differential CI](https://github.com/mgkaiser/6502/actions/runs/53171845690) passed
both boot/storage and full graphics workloads. All 43 BASIC assertions,
both CAMERA indexed pages and lists, all four DMASHOW indexed pages,
GDCLIST indexed and RGB frames, sprite checks, and initial/saved/cleaned
4 MiB SD images matched; the engines reopened and cleaned each other's
cards. BASIC firmware, emulator and both shared/FPGA RTL platform jobs
also passed. This is not physical-board certification. Merge the
qualified changes into main, then repeat the gates on the release
candidate if and when the owner resumes the preview. Steps 3–5 below are deferred; continue internal development.

## Implementation order when preview is resumed

1. **Initial qualification passed:** Board-facing FPGA simulation: run the new headless Verilator wrapper of
   `top_fpga` with phase-related clocks, real board SPI pins attached to the
   simulated card, keyboard handshake and isolated SD backing. First qualify
   `bash native/fpga-test.sh --boot-only`; correct any demonstrated firmware
   boot, SD or keyboard integration defects.
2. **Initial qualification passed:** Run `bash native/differential-test.sh` and `bash native/fpga-test.sh` in
   full. The shared workload includes CAMERA, GDC lists, sprites and DMA,
   indexed/RGB data and opposite-engine persistent-card handoff. Compare
   guest outcomes, not wall-clock timings or FPS. Keep
   `build/results.txt` stable.
3. Finish clean-checkout setup, demo catalog, programming examples, release
   packaging and documentation; test with people who did not build MGK-1.
4. Audit licensing and distribution assets, prepare the preview tag and release
   notes, and present the release candidate checklist to the owner.
5. After explicit approval, publish the GitHub preview and collect feedback.
   Prioritize crashes, reproducibility, ABI or rendering differences,
   usability and programmer workflow before additional accelerators.

## Feedback to request

- Is the install/first-launch process clear? Does BASIC feel responsive?
- Can programmers create and save their own BASIC and assembly programs?
- Are graphics, sprite, DMA and geometry APIs coherent and useful?
- What should be improved in the programmer reference, sample programs and
  workflow? What compatibility or performance problems occur on other hosts?
- Would the proposed physical I/O, expansion, case, FPGA resources and cost
  make an appealing machine? Invite critique of the preliminary carrier BOM
  and architecture, without taking orders or promising a delivery date.

Track reproducible defects and design proposals separately in GitHub issues.
Use feedback to prioritize the next milestone, not as a reason to change
published ABI casually.

## Explicitly not release blockers

- Physical FPGA purchase, PCB fabrication, case printing, USB MCU integration,
  actual HDMI/SD board bring-up, and physical acceptance.
- Physical synthesis/BRAM/resource/timing closure. Low-risk, no-hardware
  synthesis and timing feasibility work can proceed in parallel when the
  selected device/toolchain is available; report as unqualified until tested.
- New affine engine, floating-point coprocessor, 65CE02 extensions, MGK#,
  sound extensions and other planned features. Keep these proposals visible
  but outside the preview freeze unless a blocker requires them.

## Hardware decision gate after preview

Review community feedback, freeze the core feature/ABI baseline, confirm
selected FPGA resource headroom, clocks and timing, reconcile BOM and
electrical/mechanical constraints, and approve the costs before ordering or
fabricating hardware. The preview is not a hardware preorder or commitment.
