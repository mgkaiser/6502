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

DEMO adds RA–RL (12 REU checks): register readback, capacity exponent 18–24, RAM-to-REU, REU-to-RAM, round trip, fill, 64 KiB crossing, invalid REU address, I/O and ROM rejection, CPU register/carry resume, delivered IRQ3, masked pending/W1C. Expected total 36. Uses scratch RAM A200/A300 and overwrites REU bytes 0–15 and FFF8–10007. Reset exits. CI and browser runtime pending; polling is bounded only while CPU runs, not if arbiter deadlocks.

Phase 2 asynchronous fill: REU busy separated from main RAM request; command $82 runs without grant in both tops, with existing completion IRQ and busy write protection. RTL test verifies no main RAM request/write/grant during fill. DEMO RM checks CPU observes busy during 256-byte fill and then completion; expected total 37. CI/browser pending. REU↔VRAM DMA remains next; no new VRAM commands in this commit.

Phase 2 VRAM DMA candidate: commands $83 VRAM→REU and $84 REU→VRAM; BFC9 low two bits extend BFC2/3 to 18-bit VRAM address. Both video controllers arbitrate their existing CPU byte port, CPU data access wins, DMA wins over browser blitter, renderer uses separate fetch path. No main RAM grant for video DMA. Range validation rejects crossing VRAM end; synchronous read handshake and standalone round-trip/backpressure tests added. CI, integrated video arbitration tests, DEMO and physical FPGA validation pending. Concurrent writes to visible graphics can tear; no automatic vblank synchronization.

DEMO adds DA–DJ (10 VRAM DMA tests, expected total 47): high address register, VRAM→REU across 64 KiB, REU→VRAM, byte verification, both directions reject VRAM overflow, CPU observes busy during 256-byte reads/writes, full 256-byte data verification, CPU VRAM pointer/increment preservation, concurrent CPU VRAM writes/readback, IRQ3 completion. Destructive scratch VRAM $1FFF8–$20007, $30000–$300FF, $31000–$310FF, $32000–$3200F; REU $0200–$02FF. No palette/descriptor writes. CI/browser pending; physical FPGA unverified. Concurrent CPU access test does not measure renderer timing or blitter fairness.

Browser acceptance: user confirmed DEMO 47/47 passed. Added GRAPHICS/DMASHOW.bas, automatically included in preloaded FAT16 GRAPHICS directory. Four 256×240 8bpp images generated once in VRAM, saved by command $83 into four 64 KiB REU slots, then repeatedly displayed by command $84 (61440 bytes each). CPU updates palette entry 255 during DMA, polls completion and checks status; any key during playback exits and restores original palette/text mode. Destructive to REU $00000–$3EFFF (four slots, 4 KiB gaps) and visible bitmap. Requires 256 KiB REU, browser runtime and build validation pending; no vblank synchronization, so visible transfer sweep/tearing possible. Run CHDIR "GRAPHICS", LOAD "DMASHOW.BAS", RUN from root.

BASIC DMA candidate: REUSAVE ram,reu,length; REULOAD reu,ram,length; REUVSAVE vram,reu,length; REUVLOAD reu,vram,length; REUFILL reu,length,value; REUWAIT; REUBUSY(), REUSTATUS(), REUSIZE(). Length 1–65536, hardware validates end addresses, busy start/error produces illegal quantity. VRAM/fill asynchronous, RAM stalls. Tokens DC–E4 appended. DMASHOW now uses native commands. CI and browser validation pending; standalone KERNAL API not yet implemented.

BASIC 148 and RTL 213 passed CI. Added TESTS/REU.BAS (10 assertions: capacity, fill, VRAM roundtrip across REU 64K boundary, RAM roundtrip, cross-space copy, busy/wait/status, 65536-byte fill endpoint). Destructive scratch: REU 65528–65543 and 131072–196607, VRAM 196608–196623, RAM $BC00–$BC0F disk workspace; reset after testing. Browser acceptance pending. Direct SD-to-REU loading explicitly parked at user request; next after BASIC acceptance is standalone KERNAL DMA API, then graphics command processor.

## Public KERNAL DMA API
Fixed entries $F012 START (A=0 RAM→REU, 1 REU→RAM, 2 fill, 3 VRAM→REU, 4 REU→VRAM; X/Y=descriptor pointer low/high), $F015 STATUS, $F018 WAIT, $F01B SIZE (A=capacity exponent, bytes=2^A). Descriptor in readable ordinary RAM: host address LMH (high zero for RAM, 0–3 for VRAM), REU address LMH, length LM (zero=65536), fill byte, IRQ enable bit0. Fill ignores host address but descriptor high must be 0–3. START returns A=status bits 0–2, carry set on hardware error, A=1/C set if already busy, A=$80/C set for invalid operation/high byte. STATUS/WAIT return A=status and C set on hardware error; WAIT spins until idle. START preserves caller interrupt mask and zero page $06–07; A/X/Y and other flags volatile. RAM transfers stall CPU, fill/VRAM asynchronous. No reentrancy: serialize DMA ownership across BASIC, application and IRQ handlers; do not call from IRQ. Caller must protect active code, stack and firmware workspace. IRQ source 3 optional. No timeout or cancellation. BASIC continues using existing register interface. DEMO adds KA–KF (53 total) covering fill, RAM readback, roundtrip, invalid operation, status/capacity, invalid RAM range. VRAM API-specific and busy-rejection tests still pending. SD-to-REU remains parked. CI/browser validation pending.

2026-12-02: Build 152 user-confirmed 53/53. Added KG–KJ for public KERNAL VRAM DMA crossing 64K boundaries, full readback, busy rejection preserving configuration, and original fill endpoint verification. Expected DEMO 57/57; validation pending. No clock or hardware changes. SD-to-REU parked; physical FPGA validation outstanding.
