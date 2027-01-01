# MGK-1 repository development instructions

- Start with docs/PROJECT_STATE.md, which records the current decisions,
  validated baseline, workflows and open gaps. Verify live Git/PR/CI state
  rather than treating old chat or the snapshot as current remote status.
  Read only relevant sections of docs/PROGRAMMERS_REFERENCE.md, docs/BASIC.md
  and docs/ROADMAP.md as needed before changing the guest machine. Avoid
  scanning the full historical roadmap when the current snapshot suffices.
- Update docs/PROJECT_STATE.md in the same change whenever priorities,
  milestones, validation evidence, unresolved defects, or test commands
  change. Replace obsolete entries; do not append a chat transcript.
  Keep the snapshot under 100 lines, link to detail, and distinguish tested
  facts from proposals. The independent C++ emulator is the primary
  application-development target; Verilator is the RTL reference, and
  further simulator performance tuning is backlog unless requested.
- Update docs/PROGRAMMERS_REFERENCE.md **in the same commit** as any change
  affecting the memory or zero-page map, I/O registers, interrupts, CPU
  behavior, ROM/KERNAL ABI, file/descriptor formats, device timing, or
  emulator-versus-RTL feature parity. Update the corresponding ca65 include,
  examples and tests as needed. Do not repurpose reserved addresses or
  renumber established public ABI entries silently.
- Run `python3 scripts/check_programmers_reference.py`. If a tracked source
  changed, audit it and update the reference where necessary, then run
  `python3 scripts/check_programmers_reference.py --refresh-fingerprints`.
  Commit the reference along with the audited sources. Add new ABI-defining
  source files to the checker's SOURCES list. Do not refresh fingerprints
  merely to silence a test failure; review the actual behavior changes.
- Keep confirmed operation, source-derived descriptions, unqualified
  behavior and future plans clearly separated. Record new validation
  results and remaining gaps; do not assume FPGA or emulator parity.
- Run the relevant emulator/RTL regressions. Keep the stable test result
  path `build/results.txt` so the existing SCP command continues to work.
  Run graphics demos after CHDIR "GRAPHICS". Test against volatile or
  isolated SD media; never overwrite the user's persistent shared card.
- Keep the board-facing FPGA and shared native RTL interfaces in the parity
  audit. Run `bash native/rtl-test.sh` when Icarus/Verilator are installed;
  the FPGA top and FPGA-specific video/REU/list tests are distinct from
  the emulator regression. Record known differences and untested hardware
  features explicitly; never infer FPGA acceptance from emulator tests.

- Maintain docs/BASIC.md as the canonical BASIC language and extension
  reference. Any change to a BASIC keyword, grammar, argument range,
  error behavior, command implementation or token ABI must update the
  applicable syntax, examples, restrictions and validation status in the
  same commit. Add or update the relevant regression; do not renumber
  existing tokens or repurpose reserved tokens silently.
- Run `python3 scripts/check_basic_reference.py`. Its token and syntax tables
  must match firmware/basic/tokens.lock; the audited source fingerprints
  cover the builder, extension implementation, console and SD services.
  After reviewing behavior and updating the manual, run
  `python3 scripts/check_basic_reference.py --refresh-fingerprints`.
  Include new BASIC-defining sources in the checker. Do not refresh hashes
  merely to silence a failing check. The firmware workflow and emulator
  regression both enforce this gate.

- At significant RTL milestones, maintain FPGA utilization/timing history and BOM deltas against the provisional Tang Mega 138K non-Pro target per ROADMAP.md. Report missing synthesis evidence explicitly, warn at 80% resource utilization, escalate at 90% or fit/timing failure, and notify the owner with quantified cost impact before recommending a module change. No purchase or baseline change without approval.
