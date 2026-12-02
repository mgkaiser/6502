# REU phase 2 — standalone controller
24-bit REU address, configurable capacity (default 256 KiB). Main RAM address 16-bit. All ranges validated before any transfer. Synchronous two-cycle byte transfers under external bus grant. No host shortcuts.
| Offset from BFC0 | Function |
|---|---|
| 0 | status busy bit0, done bit1, error bit2; W1C done/error |
| 1 | write 80 RAM→REU, 81 REU→RAM, 82 fill REU |
| 2–3 | RAM address little endian |
| 4–6 | REU address little endian |
| 7–8 | length little endian, zero=65536 |
| 9 | reserved |
| A | IRQ enable bit0 |
| B | fill byte |
| C | capacity address bits |
| D–F | reserved |
Descriptors unchanged after transfer; writes ignored while busy. IRQ pulse on completion or rejected command if enabled. Intended source 3. Main RAM range 0000–BEFF; fill ignores RAM address. Reset cancels operation, retains memory contents. No CPU bus integration yet: must validate RDY and synchronous RAM timing before connecting. VRAM arbitration and firmware API follow.

Integration candidate: BFC0–BFCF in both tops, IRQ source 3. Arbiter changes grant at falling phi2 after CPU cycle completion; next rising edge services the selected RAM master. CPU I/O selects are disabled during grant. Fill currently also requests ownership. CPU runtime validation pending.
