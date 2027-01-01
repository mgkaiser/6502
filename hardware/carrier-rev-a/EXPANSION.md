# MGK-1 slot-aware expansion interface — proposed specification

Status: design and mechanical requirements only. No RTL, firmware, card,
connector pinout, electrical schematic, CAD model or purchase authorization.
Community software preview is not dependent on implementing this interface
or purchasing hardware. This design refines the original roadmap proposal
for an indexed buffered expansion bus; the guest register reservation is
retained, but the initial physical transport is proposed to be FPGA-master SPI
rather than a directly exposed parallel 6502 bus.

## 1. Mechanical architecture

- The current carrier outline is a **provisional 150 x 100 mm**. No finalized
  enclosure dimensions, stack heights, card outlines or component clearances
  exist. Do not claim that the current concept fits a card.
- Design for two internal expansion card positions initially and up to four
  logical slots. Provide a keyed, buffered expansion connector and a
  stackable mezzanine or small passive riser/backplane with independent slot
  selection and supported mounting positions. Both a side-by-side layout and
  a stacked configuration may be evaluated; mechanical stackability does not
  imply common fixed I/O addresses.
- Provide standardized mounting holes, nonconductive spacers/standoffs and a
  defined maximum card outline and upper/lower component envelope. Retain
  access to SoM mating connectors, microSD, debug/recovery and carrier cables.
  Keep cards and standoffs clear of tall motherboard components and do not
  obstruct the FPGA heatsink airflow. Locate a card above a low-profile region
  or use a riser if the central SoM makes overlap impractical.
- Establish carrier-to-card spacing from the tallest **installed** component
  including the SoM mating height, heatsink, headers, regulators and cables;
  include underside components/solder tails, mechanical tolerances, vibration
  and assembly tool access. A starting planning margin of 5 mm between
  component envelopes is not a validated thermal or electrical clearance.
  Final dimensions require vendor drawings, 3D interference checks and
  sustained-load thermal tests. Board pitch and case height remain TBD.
- Case: printable base, removable lid and optional printable spacer frames /
  taller lid. Leave access for card external ports using replaceable rear/side
  panels or blanks. Provide ventilation, strain relief and service access.
  A stock two-position case and an optional four-slot extension are design
  targets, not validated fit claims. Retain editable CAD + STL/3MF and check a
  prototype before any physical release.
- No live insertion/removal in Rev A. Power off the whole system before adding
  or removing a card. Do not allow a partially seated card to short supply or
  opposing signals.

Illustrative section (not dimensioned):
```text
 removable lid / optional spacer frame
 +---------------------------------------+
 |  expansion card 2 (optional riser)    |
 |  standoffs + component clearance      |
 |  expansion card 1                    |
 |  open airflow / component keepout    |
 |  [SoM + heatsink]    [carrier parts]  |
 |  150 x 100 carrier (provisional)      |
 +---------------------------------------+
```

## 2. Electrical / physical transport

An FPGA-master, 3.3 V SPI peripheral bus is the initial preferred transport.
Do not expose raw 6502 address/data pins or grant an external card uncontrolled
CPU bus ownership. Shared SCLK and MOSI, selected-card-only MISO, separate
chip-selects and interrupt indications allow multiple identical cards on
one bus without an address conflict.

| Planned signal group | FPGA GPIO count |
|---|---:|
| Shared SCLK, MOSI, MISO | 3 |
| Shared card RESET | 1 |
| Independent chip selects CS[0..3] | 4 |
| Independent IRQ[0..3] | 4 |
| Reserved for presence, flow control or future use | 4 |
| **Total preliminary allowance** | **16** |

Power and multiple ground-return pins are additional connector pins, not
counted as FPGA GPIO. Reserve and validate the actual module I/O banks, voltage
levels, clock rates, connector stack heights, capacitance/stubs, buffering,
series termination and ESD protection. No 5 V logic on 3.3 V inputs; determine
whether to supply protected 3.3 V and/or separately protected 5 V power, per-slot
current limits, aggregate PSU/inrush budget, ground return and backfeed
prevention. Default CS inactive, card MISO high impedance while unselected or
reset, IRQ deasserted on reset. Use dedicated synchronized slot IRQ inputs
(e.g. open-drain active-low with carrier pullups, subject to review).
Use hardware chip-select exclusivity, not a card-selected software address
shared across every card. A riser/backplane must route a different CS and IRQ
to each slot; a straight pass-through connector with every card wired to CS0
is not compliant. An explicit slot strap/remapping scheme is an alternative
if stacking connectors require it. Avoid unlimited unsupported stack depth.

Define final serial framing (read/write opcode, 16-bit local address,
payload, status/turnaround), transaction length, SPI mode, initial discovery
speed, maximum qualified clock, error/timeout and recovery behavior before
schematic/RTL implementation. Undefined or empty slot reads must not hang.
No peripheral bus mastering, DMA or network/security assumptions in Rev A.
Future DMA/burst transfers require explicit arbitration and ownership design.

## 3. Guest I/O proposal

The current 256-byte I/O page is limited. Preserve roadmap's reserved
`$BFD0-$BFDF` block, with these **proposed**, not implemented, offsets.
Each of four slots has a 16-bit (64 KiB) local register/address space
independent of the other slots. This is a window, not 256 KiB of CPU-mapped RAM.
No existing register is relocated; do not expose these registers to programs
until implemented and the canonical programmer reference is updated.

| Relative address | Proposed name | Purpose |
|---|---|---|
| +0 | EXPSELECT | Slot 0–3; invalid selections rejected |
| +1 | EXPADDRL | Local device address low byte |
| +2 | EXPADDRH | Local device address high byte |
| +3 | EXPDATA | Staged write byte / last completed read byte |
| +4 | EXPSTATUS | Busy, done, error / presence information as defined |
| +5 | EXPCOMMAND | Start read or write; command/error handling |
| +6 | EXPIRQ | Per-slot pending interrupt bits; acknowledge semantics |
| +7 | EXPCONTROL | Auto-increment and controller options |
| +8..+15 | Reserved | Future capabilities/transfer FIFO; no scratchpad ABI |

Initial transaction semantics:
- The FPGA controller latches slot, address, operation and write byte on a
  valid command, asserts only that slot's CS, arbitrates one serial transaction
  at a time, and publishes finished data and status atomically. Software polls
  busy/done/error or uses a completion indication if explicitly defined.
  Do not hold the 6502 halted indefinitely for slow cards.
- Reject an overlapping START deterministically (busy/error, no corrupted
  in-flight command); staged-register writes during busy cannot mutate the
  latched transaction. Define idle write/clear semantics and stable completed
  read data. Auto-increment increments the 16-bit address on successful
  completion, wraps locally, and does not select a different card.
- Empty slot, invalid slot/op, absent/malformed response and timeout must
  complete with a visible status and release CS. Reset aborts a transaction
  and deasserts CS; do not infer a partial write was automatically rolled back.
  Specify failure recovery and data validity in final ABI.
- Optional future FIFO/burst extension: use remaining offsets only after
  full memory/IRQ map review, support explicit length and bounds. Rev A
  single-byte transactions need not match parallel bus throughput.

## 4. Interrupt and software ownership

Four independent per-slot IRQ indications are sampled/synchronized by the
controller and mapped to a pending bitmap, one bit per slot. More than one
may be pending simultaneously. Acknowledge a serviced bit only after clearing
the device condition; an asserted level can reassert. Preserve other
simultaneous pending bits (set wins simultaneous clear). The roadmap's
proposed PIC source 14 is the expansion aggregate; it remains reserved
in current silicon/RTL until implemented and audited. Routine expansion IRQ
must not use RESTORE NMI.

The shared EXPSELECT/address/data window is a controller resource, not
per-process state. KERNAL drivers must serialize transactions; ISR handlers
must not clobber in-flight parameters. A bounded handler may read/ack pending
bits and defer device access, or save/restore an idle window with defined
ownership. Do not disable all interrupts for arbitrarily long transactions.
Acknowledge PIC after servicing enabled pending cards, following existing IRQ
contract. Define per-slot enable/mask and fairness during ABI review.

## 5. Discovery, configuration and programming

All cards implement an identification/capability header at a standardized
local address (proposed address zero, exact byte format pending):
- Signature/magic and discovery/interface version.
- Manufacturer/vendor ID, product/device type, hardware revision.
- Capabilities and protocol revisions; driver class, optional size/rate limits.
- Valid/absent response protocol distinguishable from floating MISO; never
  interpret all-ones/all-zeros as a valid identification record.

Firmware walks slots at boot, attempts bounded discovery, builds a device
table and selects a compatible driver or reports an unknown device. Missing
optional cards are nonfatal, malformed/unrecognized cards are safely ignored
with a diagnostic. Two identical device types can coexist and are identified
by slot (a persistent serial number may be an optional field). Future user
diagnostic command (illustrative only, not a current BASIC keyword):

```text
DETECT
SLOT 0: ETHERNET ADAPTER
SLOT 1: SOUND SYNTHESIZER
SLOT 2: EMPTY
SLOT 3: EMPTY
```

Use KERNAL/ca65 helper routines, BASIC diagnostics and MGK# driver support
when implemented. Provide expansion examples, mock/emulator device plugin
or deterministic simulated peripheral, and a public electrical/protocol
reference for third-party card authors. Keep firmware, emulator, native RTL
and FPGA integration in parity; document the actual MMIO ABI in
[PROGRAMMERS_REFERENCE.md](../../docs/PROGRAMMERS_REFERENCE.md) in the same
commit as implementation.

## 6. Acceptance / implementation order

1. Review proposal as part of the community preview; expansion is a future
   device, not a preview dependency. Reserve carrier pin/board/mechanical
   allowance before carrier layout. Verify conflicting planned I/O and PIC
   allocations (input, future accelerators, sound, etc.).
2. Choose actual connector, pinout, power/reset scheme, card keepout and
   case geometry using selected FPGA module mechanical/thermal data. Update
   carrier schematic/BOM and optional riser/extension cost separately;
   do not infer that the preliminary JEXP or CASE allowance purchases a
   fully designed stack/backplane.
3. Freeze serial framing, ID block, status/timeout and IRQ semantics.
   Specify device register examples and build matching RTL, emulator
   and test fixtures.
4. Regress one card, two identical cards, four slots, selection/read/write,
   wrap, busy start, interrupt concurrency/W1C/level reassert, no responder,
   incompatible ID, response timeout, reset during transfer, CPU-device
   contention and recovery; cross-engine equivalent guest-visible results.
5. Validate enclosure assembly, underside/headroom and ventilation with
   installed cards, rails/inrush, signal integrity and reliable reads/writes
   across all supported slots at qualified clock rates. No board procurement
   or physical qualification implied by this document.
