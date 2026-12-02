# Regression gate

Run both GitHub Actions workflows on every change. Require successful firmware assembly, token ABI check, ROM banking, both top compilations, lint and video functional regression. Pull published ROM into 8bitworkshop, boot BASIC, run DEMO and record every result. Reset afterwards. DEMO is destructive to BASIC and scratch RAM/VRAM. Run TESTS/MATH.BAS, STRINGS.BAS, VIDEO.BAS, DISK.BAS, BANK.BAS, INPUT.BAS, KEYBOARD.BAS and WRAP.BAS; inspect expected output and exercise keyboard manually. Run GRAPHICS demos for visual rendering, scrolling and sprites. Disk test writes temporary files; use disposable SD image.

DEMO R tests $0300-$3FFF and $A000-$BEFF with complementary address-derived patterns, excluding loaded diagnostic image, zero page, stack and console page. B checks selector/fixed byte; V checks four VRAM regions; I checks unallocated I/O; C checks CPU arithmetic/decimal/stack/indexed addressing; A checks VRAM address advance; T aggregates results. This is not exhaustive CPU, memory or rendering certification. Add IRQ, timer, RESTORE and DMA cases as features land. Hardware-specific tests require actual FPGA. 

Master BASIC suite: LOAD "TESTS/ALL.BAS" then RUN (or CHDIR "TESTS" and LOAD "ALL.BAS"). Runs numeric/string/VRAM/bank checks in one program using GOSUB, because LOAD replaces the active BASIC program. Prints stable case IDs, expected/actual on mismatch, and totals. Disk and interactive tests remain separate; interpreter errors stop execution at the reported line. DEMO RAM and VRAM failures print address (VRAM region for V), expected and actual in hex; other diagnostic failures still require finer instrumentation.

POW and SQR use tolerance 1E-6 + 1E-5 * ABS(expected); integer arithmetic and string assertions remain exact. Runtime confirmed LEFT$ repair and 16/17 assertions before tolerance adjustment.

IRQ/sprite DEMO cases Q (four delivered IRQs), X/Y (position), M (remaining movement), F (animation frame), U/W (VRAM position), G (VRAM glyph low byte). Bounded wait; mismatch prints expected and actual hex before case result. Tests exercise actual fixed-ROM sprite service, not BASIC command parsing. Reset after DEMO.

### KERNAL IRQ API (DEMO)
J installs source 9 and checks vector/carry; E enables source 9, checks I preservation and real timer delivery; D disables with I clear and verifies masked pending without delivery; N rejects invalid sources; Z checks source 31 vector and mask boundary. All must report P. Waits are bounded. Reset after DEMO.

DEMO pauses after 26 output lines. Capture each page before pressing a key; final T result remains on screen.

Final summary reports executed, passed and failed counts in decimal; T is not counted. Expected clean run: 024 executed, 024 passed, 000 failed. Header traversal uses 16-bit pointer.

Bus arbiter timing test runs in RTL CI; integrated CPU DMA/IRQ tests remain pending.

DEMO adds RA–RL (12 REU checks): register readback, capacity exponent 18–24, RAM-to-REU, REU-to-RAM, round trip, fill, 64 KiB crossing, invalid REU address, I/O and ROM rejection, CPU register/carry resume, delivered IRQ3, masked pending/W1C. Expected total 36. Uses scratch RAM A200/A300 and overwrites REU bytes 0–15 and FFF8–10007. Reset exits. CI and browser runtime pending; polling is bounded only while CPU runs, not if arbiter deadlocks.

Phase 2 asynchronous fill: REU busy separated from main RAM request; command $82 runs without grant in both tops, with existing completion IRQ and busy write protection. RTL test verifies no main RAM request/write/grant during fill. DEMO RM checks CPU observes busy during 256-byte fill and then completion; expected total 37. CI/browser pending. REU↔VRAM DMA remains next; no new VRAM commands in this commit.

Phase 2 VRAM DMA candidate: commands $83 VRAM→REU and $84 REU→VRAM; BFC9 low two bits extend BFC2/3 to 18-bit VRAM address. Both video controllers arbitrate their existing CPU byte port, CPU data access wins, DMA wins over browser blitter, renderer uses separate fetch path. No main RAM grant for video DMA. Range validation rejects crossing VRAM end; synchronous read handshake and standalone round-trip/backpressure tests added. CI, integrated video arbitration tests, DEMO and physical FPGA validation pending. Concurrent writes to visible graphics can tear; no automatic vblank synchronization.

DEMO adds DA–DJ (10 VRAM DMA tests, expected total 47): high address register, VRAM→REU across 64 KiB, REU→VRAM, byte verification, both directions reject VRAM overflow, CPU observes busy during 256-byte reads/writes, full 256-byte data verification, CPU VRAM pointer/increment preservation, concurrent CPU VRAM writes/readback, IRQ3 completion. Destructive scratch VRAM $1FFF8–$20007, $30000–$300FF, $31000–$310FF, $32000–$3200F; REU $0200–$02FF. No palette/descriptor writes. CI/browser pending; physical FPGA unverified. Concurrent CPU access test does not measure renderer timing or blitter fairness.

Browser acceptance: user confirmed DEMO 47/47 passed. Added GRAPHICS/DMASHOW.bas, automatically included in preloaded FAT16 GRAPHICS directory. Four 256×240 8bpp images generated once in VRAM, saved by command $83 into four 64 KiB REU slots, then repeatedly displayed by command $84 (61440 bytes each). CPU updates palette entry 255 during DMA, polls completion and checks status; any key during playback exits and restores original palette/text mode. Destructive to REU $00000–$3EFFF (four slots, 4 KiB gaps) and visible bitmap. Requires 256 KiB REU, browser runtime and build validation pending; no vblank synchronization, so visible transfer sweep/tearing possible. Run CHDIR "GRAPHICS", LOAD "DMASHOW.BAS", RUN from root.

BASIC DMA candidate: REUSAVE ram,reu,length; REULOAD reu,ram,length; REUVSAVE vram,reu,length; REUVLOAD reu,vram,length; REUFILL reu,length,value; REUWAIT; REUBUSY(), REUSTATUS(), REUSIZE(). Length 1–65536, hardware validates end addresses, busy start/error produces illegal quantity. VRAM/fill asynchronous, RAM stalls. Tokens DC–E4 appended. DMASHOW now uses native commands. CI and browser validation pending; standalone KERNAL API not yet implemented.

BASIC 148 and RTL 213 passed CI. Added TESTS/REU.BAS (10 assertions: capacity, fill, VRAM roundtrip across REU 64K boundary, RAM roundtrip, cross-space copy, busy/wait/status, 65536-byte fill endpoint). Destructive scratch: REU 65528–65543 and 131072–196607, VRAM 196608–196623, RAM $BC00–$BC0F disk workspace; reset after testing. Browser acceptance pending. Direct SD-to-REU loading explicitly parked at user request; next after BASIC acceptance is standalone KERNAL DMA API, then graphics command processor.
