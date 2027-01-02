# MGK-1 current project state

Last updated: 2027-01-01. Read this first on every new MGK-1 session.
This is a compact handoff, not a specification or live Git-status report.
Replace outdated entries in the same change that alters them; link to detail.
Verify the current HEAD, branches, PRs and CI with Git/GitHub before acting.

## Direction and owner decisions

- One coherent repository, [mgkaiser/6502](https://github.com/mgkaiser/6502), with main as the integration branch. The native C++ emulator, native Verilator reference and board-facing FPGA RTL share guest firmware, SD format and documented ABI.
- Emulator is the primary interactive/programming environment; Verilator is the functional RTL reference. Further simulator performance tuning is backlog, not the current development goal. Native macOS is much faster than SSH/X11.
- **Community preview is ON HOLD (owner decision, 2027-01-01).** Continue internal development. No preview preparation/publication, release tag, visibility change, external feedback solicitation or hardware commitment unless the owner explicitly resumes it. [Deferred release checklist](RELEASE_PREVIEW.md).
- Provisional FPGA sizing target: Tang Mega 138K non-Pro ($120 module; $448.70 complete prototype planning estimate). Track utilization/timing and BOM deltas at hardware milestones; warn at 80%, escalate at 90% or failed fit/timing, report upgrade cost before owner approval. See [roadmap](ROADMAP.md#fpga-capacity-and-cost-tracking-owner-requirement-2027-01-01). Utilization unmeasured.
- No physical FPGA board is required for current work. No synthesis, timing closure, board bring-up, physical SPI/USB/HDMI or resource-fit acceptance has been claimed.
- Owner selected the affine engine. V1 list-only $07 affine blitter is
  implemented across the C++ emulator and shared RTL; 35 oracle vectors
  pass the user's macOS RTL run at e6c95ca (PR #12); all CI gates including
  both [guest differential jobs](https://github.com/mgkaiser/6502/actions/runs/53177241243)
  passed there. User observed clipped
  rotation/shear: demo now derives full transformed bounds, verifies all 16
  corner texels, and has a safe persistent-card installer. Headless emulator,
  installer, full emulator-only guest workload and documentation gates pass. Requalify updated
  guest differential before merge. Next: affine scanline background (phase 2),
  convex textured quadrilaterals/triangles and 3D polygons (phase 3).
  Owner requires [first-class BASIC access for all implemented hardware](BASIC_EXTENSIONS_PLAN.md),
  in parallel with these stages. BASIC affine wrappers ($E8–$EB) build and pass local firmware/C++
  regression, including 8 pixel assertions, typed LIST round-trip, exact
  Q16.16 record checks, invalid arguments and existing disk persistence.
  See [syntax](BASIC.md#affine-texture-blits). The ROM and SD seed have been
  rebuilt; native/board guest qualification pending for the new firmware. FPU, MGK#,
  expansion and hardware remain proposals.

- Owner added [banked BASIC extensions](ROADMAP.md#planned--banked-basic-extensions-2027-01-01)
  to the roadmap as a prerequisite for substantial new BASIC coverage:
  bank 1 core, fixed-ROM call gates, reserved banks 6–14 for extension
  modules, initial graphics migration, token compatibility and per-bank
  size reporting. Planning only; no ROM banking ABI change yet.

## Qualification checkpoint

Tested integration before final merge: `e95472300ee64b9fecb981f0742deb8ea5daa8ea` (PR #11).
User's native macOS Verilator 5.054 log, 2027-01-01: short FPGA BASIC/SPI
gate and full board-top regression **PASS**. Both [Linux differential jobs](https://github.com/mgkaiser/6502/actions/runs/53171845690) passed on that revision; BASIC firmware, emulator, Linux/macOS RTL workflows green.

- All 43 original BASIC assertions: ALL 17, REU 10, LIST 5, MATHHW 6, DIVHW 5.
- GDCLIST indexed + rendered RGB exact; CAMERA two paused indexed pages and two generated REU lists exact; SPACE sprite intermediate movement, both glyphs and four rendered endpoints; DMASHOW four REU pages and palette restore.
- Initial, saved and cleaned 4 MiB SD images byte-identical; opposite-engine open/LOAD/RUN/DELETE/RMDIR/CATALOG pass. Board test used actual modeled SPI pin path (1,567,736 selected rising edges in full workload).
- Prior macOS RTL Icarus 13.0 / Verilator 5.054: all 19 testbenches and both lint runs passed (#9).
- PR #10 adds the maintained BASIC manual (104 token assignments, 36 MGK syntax entries, two reserved tokens) and CI/source-audit checker. PR #11 adds the board-facing differential test and extends the shared workload; no production RTL/ROM change.
- These are **tested guest-workload equivalence**, not proof of cycle-exact emulation, exhaustive CPU/peripheral parity, or physical hardware behavior. Re-run appropriate gates for new changes.

## Technical orientation — follow the detailed references

- Custom 65C02 machine; 48 KiB CPU address space below ROM minus I/O page, banked 8 KiB ROM at $C000 and fixed 8 KiB ROM at $E000, 256 KiB VRAM, separate default 256 KiB REU. I/O $BF00–$BFFF. CPU speed selectable 1/2/4/8 MHz, default 8 MHz.
- Existing graphics: 256×240 bitmap/tile modes, 64 hardware sprites, BASIC service for 8, scrolling/splits, collisions, asynchronous blitter, GDC lists/polygons, fixed-point math and REU geometry/page presentation. Actual guest behavior and limitations are in the canonical reference.
- BASIC uses production built/published ROM and tokenized FAT16 files. Native executables use MGK1 header; treat live BASIC, zero page, KERNAL workspaces and IRQ ownership according to the reference.
- Implementation: `emulator/` C++; `6502_simulator.v` native RTL; `6502_fpga.v` board RTL; `native/fpga_fixture.v` test-only board/SPI wrapper; `firmware/` and `build_basic.py` ROM; `GRAPHICS/` guest demos.
- [Programmer's reference](PROGRAMMERS_REFERENCE.md): memory/I/O/zero page, ROM APIs, formats, timing and compatibility. [BASIC manual](BASIC.md): all implemented keywords, arguments and token ABI. [Roadmap](ROADMAP.md): detailed history and designs; read relevant sections only. [Engineering instructions](AGENTS.md): mandatory maintenance/testing.

## Commands and working habits

From repository root on Mac; dependencies and Linux setup in
[emulator guide](../emulator/README.md) and [native guide](../native/README.md).

```sh
make -C emulator -j4 all
./build/emulator/mgk1-emu
bash emulator/test.sh
bash native/rtl-test.sh
bash native/differential-test.sh
bash native/fpga-test.sh --boot-only
bash native/fpga-test.sh
python3 scripts/check_programmers_reference.py
python3 scripts/check_basic_reference.py
```

- Test output stays at **build/results.txt** (overwritten by successive test runs, allowing the same SCP command). Entire root build/ is ignored, including local SD data. Do not delete local build/ indiscriminately: it can contain the persistent card.
- Normal interactive emulator and native simulator share `build/sdcard.img`, with exclusive writer lock; close one before opening the other. Use volatile/isolated cards for tests, never overwrite the user's persistent image.
- Install affine demo to existing shared card (close both engines): `make -C emulator headless`, `python3 scripts/install_affine_demo.py`; then CHDIR "GRAPHICS", LOAD "AFFINE.BAS", RUN. Installer stages and verifies the file, retains a backup, refuses conflicting files.
- Affine interactive demo (no card modification): `./build/emulator/mgk1-emu --volatile-sd --script emulator/affine-workload.txt`.
- Guest demos: enter `CHDIR "GRAPHICS"` before loading/BRUNning; CAMERA.PRG is an established geometry demo. Tests directory contains ALL.BAS and other regressions. Use fresh seeded media when demo preloads are needed, not the user's existing card.
- Create short-lived task branches and PRs; check CI/user evidence, merge when the owner authorizes. Keep emulator and FPGA guest behavior aligned. Do not hide regressions by changing test expectations or refreshing fingerprint tables without auditing sources.
- For any ABI or BASIC change, update the corresponding canonical manual, tests and source fingerprints in the same commit. Update this snapshot for durable decisions/status and link to evidence; do not accumulate a diary. Never claim a toolchain test ran if unavailable.
