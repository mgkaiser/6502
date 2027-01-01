# MGK-1 carrier board Rev A — preliminary feasibility

Status: design study only, 2026-12-31. Branch hardware/carrier-rev-a. Main roadmap remains authoritative. No schematic, footprint, Gerber, synthesis sign-off, assembly quote or purchase authorization yet. Do not order parts from this study until compatibility is checked. This branch intentionally owns board feasibility files only; emulator/RTL development proceeds independently.

## 1. Candidate module and alternatives

| Candidate | Logic / memory | Observed module price | Disposition |
|---|---|---:|---|
| Sipeed Tang Mega 138K non-Pro SOM (GW5AST-LV138PG484A) | 138,240 LUT4, 6,120 Kbit block SRAM, 298 18x18 multipliers; 1 GB onboard DDR3; 64/128 Mbit SPI flash depending on revision; 35 x 45 mm | $89.82 item + $30 delivery in one reseller listing; other listing $131 item; higher reseller $193.80 | First synthesis/price candidate; prefer silicon revision C (verify exact module revision), not Pro or Console interchangeable connector assumption |
| ALINX AC7100B (XC7A100T) | Artix-7, 1 GB 32-bit DDR3, 16 MB QSPI; pluggable 4x80-pin mating connectors | $239 excluding VAT | Fallback if Gowin toolchain or fit fails; own carrier connector/power checks |
| ALINX AC7200 (XC7A200T) | Artix-7, 1 GB DDR3; 200T-class | $299 excluding VAT | Larger fallback; additional logic headroom if required |

Sources: [Sipeed non-Pro technical reference](https://wiki.sipeed.com/hardware/en/tang/tang-mega-138k/mega-138k.html), [reseller listing $89.82](https://www.ebay.com/itm/358881038159), [reseller listing $131](https://www.ebay.com/itm/920281763433), [AC7100B listing](https://fpgapro.com/product-detail/fpga-modules/artix-7/ac7100b-fpga-som-with-amd-artix-7-xc7a100t), [AC7200 listing](https://www.fpgapro.com/product-detail/fpga-modules/artix-7/ac7200-fpga-som-with-amd-artix-7-xc7a200t). Prices observed 2026-12-31, variable, not verified quotes. Do not infer FPGA LUT4 and Artix LUT6 equivalence. Sipeed documents distributed SRAM errata on B silicon; require C where possible and do not budget distributed RAM until validated. Check source authenticity, stock, connectors and returns before buying. Confirm toolchain/licensing for actual part and host platform; retain Mac native simulation, use supported Linux/Windows synthesis host if required ([Gowin license](https://www.gowinsemi.com/en/support/license)). 

## 2. Hardware architecture / memory

```mermaid
flowchart LR
 PSU[External regulated 5 V supply] --> PWR[Protection and power tree]
 PWR --> SOM[FPGA SoM: FPGA, DDR3, configuration flash]
 PWR --> HUB[Four-port USB hub and per-port switches]
 PWR --> MCU[RP2040 input coprocessor]
 K[Keyboard] --> HUB
 M[Mouse] --> HUB
 J1[Joypad 1] --> HUB
 J2[Joypad 2] --> HUB
 HUB <-->|USB FS upstream| MCU
 MCU <-->|SPI + ready| SOM
 SOM --> VIDEO[DVI-compatible TMDS HDMI connector]
 SOM --> AUDIO[I2S stereo DAC / line out]
 SOM --> SD[microSD SPI]
 SOM <-->|I2C| RTC[Battery-backed RTC]
 SOM <-->|SPI| FLASH[Firmware flash / recovery]
 SOM --> DBG[JTAG / UART / expansion]
 BTN[Reset, RESTORE, recovery] --> SOM
```

- Current main RTL top is `top_fpga` in `6502_fpga.v`: phase-related system and renderer clocks, RGB/sync, SD SPI, RESTORE. Current REU default A=18 (256 KiB) in reu.v. vram_fpga.v uses a dual-clock general array and separate descriptors/palette/scanline banks. RTL functionality and physical synthesis are different milestones. Use the other development branch's latest accepted parity commit for eventual synthesis; this study must not freeze its logic.
- Logical memory floor: 48 KiB CPU RAM + 128 KiB ROM shadow + 256 KiB VRAM = 432 KiB (3,456 Kibit); REU default 256 KiB gives 688 KiB (5,504 Kibit). Current RAM_sync uses a 64 KiB array, so physical demand with 256 KiB REU is closer to 704 KiB (5,632 Kibit) before palette, line buffers, FIFO, geometry, block packing/replication and DDR controller. Tang 138K claims 6,120 Kbit BSRAM; raw bit total is not a fit proof. Do not build an all-BRAM REU by default. Proposed first mapping: preserve guest 48 KiB RAM + ROM shadow + dual-clock VRAM in internal BRAM with documented access semantics; place REU in module DDR3 via controller and burst/cache adapter, initially 256 KiB visible for parity then capacity configurable up to 24-bit address space (16 MiB). No guest access to unused physical DDR until designed. If BRAM mapping fails, evaluate DDR-backed shadow ROM with prefetch or banked VRAM line buffers; do not silently modify guest timing/ordering.
- Clock generation: current RTL nominal ~19.43 MHz system, ~77.72 MHz renderer, ~4.86 MHz guest pixel clock. Use PLL/clock enables as specified, do not derive CPU timing from HDMI output or host render rate. Add output scan converter: capture guest image and output standard monitor timing e.g. 640x480p60 with 2x guest active pixels and borders (256x240 -> 512x480), independent clock domain; preserve guest raster/IRQ/NMI and presentation cadence. Need validated buffering/CDC (a full-image double buffer costs 120 KiB at 8bpp, budget explicitly; line buffering or DDR-backed scan conversion possible), palette color correctness incl mid-frame palette changes, standard pixel rate and TMDS serialization. Validate exact I/O bank capabilities and rate; use source-side HDMI ESD, +5V overcurrent protection and safe DDC/HPD translation. DVI video only; audio via DAC. If FPGA native TMDS cannot work, add transmitter (not yet budgeted).
- Power: external certified regulated 5 V / 5 A adapter provisional; four external USB ports allocate 0.5 A each (2 A total) plus SoM/MCU/hub/SD/DAC/RTC/rails. Reserve 3 A for compute and peripherals only as planning budget, measure real operating/inrush load, validate connector/wiring/current ratings, individual USB port protection and no external-backfeed condition; use switched/peripheral rails and independent 3.3 V supply where necessary. Confirm non-Pro SoM input power and I/O voltages against exact vendor documentation before schematic. No bare FPGA core power rails on carrier if SoM integrates them. Power-on reset and independent physical RESTORE, recovery and rail test points.
- Input: RP2040 module prototype with native USB host linked internally to self-powered USB2514B hub; four external ports, per-port power switches and fault feedback; follow both vendor reference circuits, validate full/low-speed devices, no direct 5 V into 3.3 V GPIO, no host VBUS backfeed. Pico module USB access/interconnect must be explicitly designed/verified; substitute native-USB RP2040 circuit if module impractical. CPU sees existing keyboard FIFO and new mouse/joypad registers, no guest USB stack. SPI + notification preferred; transport exact protocol pending.
- Storage: separate dedicated firmware/recovery SPI NOR candidate 8 MiB with flash-partition design pending; module QSPI reserved for configuration until documented safe shared boot/update path. microSD SPI at 3.3 V + card-detect, FAT16 media partition. RTC via I2C PCF8523 candidate and non-rechargeable CR2032 (no charging). I2S line-level stereo DAC; speakers/amplifier optional.
- Programming: preserve SoM vendor JTAG and UART/debug connections, independent MCU SWD/BOOTSEL and recovery. Keep module replaceable rather than solder FPGA directly.

## 3. Mechanical / connector concept

Provisional 150 x 100 mm four-layer carrier (not enclosure commitment). Top layer components/signals; L2 solid ground; L3 power/slow signals and reference as stackup permits; L4 signals. Fabricator stackup and impedance checked before routing: USB differential 90 ohm and TMDS differential 100 ohm nominal; no routing over plane splits. Place SoM centrally with mounting holes and thermal/keepout envelope; rear board edge video/power/line out, side/front edge 4 USB-A, microSD, switches, indicators. Position hub at USB connectors; MCU near hub upstream, power entry/protection near power connector, DAC separated from switch-mode/high-speed noise. Do not use Pro/Console drawings as non-Pro mating footprints. Obtain exact non-Pro connector mechanical drawings and pinout spreadsheet; validate mating part, stack height, pin 1, GPIO banks, grounds and mounting location before KiCad capture. Keep headers accessible without removing SoM.

### Preliminary pin budget (not pin assignment)

| Interface | Signal budget | Notes |
|---|---:|---|
| DVI/TMDS output | 8 + 4 | Four differential pairs + DDC/HPD/enable; board-side connectors must meet bank constraints |
| MCU SPI | 6 | CLK, MOSI, MISO, CS, ready/IRQ, reset |
| SD SPI | 5 | CLK, MOSI, MISO, CS, card detect |
| Stereo I2S | 4 | BCLK, LRCLK, DATA, optional MCLK |
| RTC I2C | 3 | SCL, SDA, optional alarm |
| Firmware SPI NOR | 4 | Separate CS/clock/data |
| UART | 2 | RX/TX |
| Buttons/LEDs | 7 | Reset, RESTORE, recovery, status LEDs; optional direct power control |
| Expansion allowance | 16 | Provisional SPI budget: shared SCLK/MOSI/MISO/reset, 4 CS, 4 IRQ, 4 spare; power/ground extra |
| **Total** | **59** | Excludes dedicated JTAG, supply/grounds, module internal DDR signals, clock resources; validate banks rather than just count pins |

### Slot-aware expansion (proposed)

Design in two internal card positions and four logical independently selected slots. Preferred FPGA-master 3.3 V SPI transport and indexed guest I/O window; no hot-plug or bus mastering. Evaluate a riser/stackable mezzanine with separate CS and IRQ routing, components/heatsink clearance, power limits and replaceable I/O blanks. See [expansion specification](EXPANSION.md) for the provisional mechanical envelope, interface, discovery, timing/error and acceptance requirements. The 16 GPIO allowance is not a finalized pinout.

### 3D-printed enclosure (required)

Design a custom two-piece 3D-printable case after the board outline, connector positions, mounting holes and maximum module/heatsink heights are verified. Provide editable parametric CAD source and exported STL/3MF files (STEP where practical), printable without exotic tooling. Prefer ventilated PETG or suitable temperature-resistant material, a removable lid, nonconductive supports, standoffs/fasteners or heat-set inserts, accessible SD card, USB, video, audio, power, switches and LEDs; allow access for service and module replacement. Validate cable clearance, connector retention, airflow and temperature under sustained load, and fit a prototype before release. Do not assume printed material provides electrical shielding or safety certification; use the external regulated supply.

BOM CASE allocation stays $10/$20/$40 low/base/high for printing material or local print service plus mounting hardware; actual print mass, material and outsourced pricing TBD. This replaces the generic enclosure line, not an additional duplicate charge. No case geometry or print files yet. Plan a removable lid and optional modular spacer/taller-lid sections for expansion cards; validate installed component envelopes, card underside clearance, mounting pitch, ventilation and cable access before selecting dimensions. Additional expansion riser/card and spacer costs are not yet quoted.

## 4. Estimated cost (USD, one working prototype)

Companion CSV is an editable planning BOM, not a production purchase list. Quantities are per system except PCB fabrication and freight (one five-board lot), and optional debugger tools. Specific component price anchors: [RP2040 Pico $4.59](https://www.digikey.com/en/products/detail/raspberry-pi/SC0915/13624793), [USB2514B-I/M2 $3.17](https://www.digikey.com/en/products/detail/microchip-technology/USB2514B-I-M2/5639468). PCB allowance is informed by [fabricator options](https://jlcpcb.com/features/4-layer-pcb) and [example 150x100mm price grid](https://circuitwish.com/pcb-cost/jlcpcb.html); $2 advertised small-board promo is not used. [Assembly setup/cost terms](https://jlcpcb.com/help/article/pcb-assembly-faqs) inform planning range only. Other part prices are allowances pending schematic and actual quotes. No labor value for our design time, tax/tariffs, new display, second prototype spin, external transmitter or unproven extra memory. Freight separate to avoid double counting; pad/tool costs excluded from base. 

| Category | Low | Base | High |
|---|---:|---:|---:|
| FPGA module | $90.00 | $120.00 | $195.00 |
| Bare PCB lot (five) | $35.00 | $45.00 | $75.00 |
| Carrier parts (one board) | $65.36 | $106.70 | $180.00 |
| Assembly (one populated board) | $25.00 | $45.00 | $85.00 |
| Assembled mainboard cash outlay | $215.36 | $316.70 | $535.00 |
| External essentials | $47.00 | $82.00 | $142.00 |
| Complete prototype before freight | $262.36 | $398.70 | $677.00 |
| Freight allowance | $30.00 | $50.00 | $85.00 |
| Complete prototype, before tax/tariffs | $292.36 | $448.70 | $762.00 |
| Optional two pads + one-time JTAG/SWD tools | $47.00 | $67.00 | $110.00 |

Amortizing bare PCBs only at base (5 boards from $45 lot -> $9 bare board per unit) gives $280.70 assembled mainboard estimate with same $45 one-board assembly allowance, excluding freight; no volume discounts assumed. Hand assembly, if equipped and safe for the chosen fine-pitch mating connectors/QFN, avoids the service allowance ($45 base) but consumes time and tools. No actual order is authorized.

## 5. Gates / handoff

1. Acquire exact candidate module docs, carrier mating connectors and reference design. Verify revision C, board availability, toolchain/licensing and programmer compatibility.
2. Synthesize accepted RTL (including geometry, GDC, actual BRAM inference and planned scan conversion plus DDR controller) on candidate; capture LUT, FF, BSRAM, DSP and PLL utilization plus worst slack; target at least 20% headroom where feasible, require no timing violations at chosen clocks. Change candidate or memory mapping if limits fail; simulation is not synthesis evidence. Do not buy a custom carrier before fit.
3. On vendor dock/dev board: validate DDR memory test and contention with CPU/raster/GDC, actual video output on monitor, boot/SD, input prototype and rails. Validate worst case concurrent DMA/gamepad/mouse, reset/recovery and power. Expose no unsupported guest features. 
4. Complete pin assignment and electrical schematic, power/signaling review, KiCad footprints/3D checks, layout and ERC/DRC. Generate actual Gerbers/drills/assembly files only from checked revisioned layout. Obtain real fabrication/assembly/part quotes and update CSV exact manufacturer SKUs.
5. Build one populated carrier (lot of five bare boards), bring up supply rails current-limited and then program/POST. Validate standalone boot and all devices; record findings before release.

Parallel development: keep changes under hardware/carrier-rev-a/ and branch hardware/carrier-rev-a; do not modify emulator, RTL or firmware during this phase. Rebase/merge current main at milestones and review shared register/pin/clock contracts before merging. This is preliminary only, no FPGA module selection approval or procurement.
