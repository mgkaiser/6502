# MGK interrupt controller specification

Implemented core controller and dispatcher; remaining peripheral sources and RESTORE are planned. This document also records the intended ABI where not yet implemented.

## Registers
| Address | Name | Access |
|---|---|---|
| $BF80–$BF83 | IRQ_PENDING | R |
| $BF84–$BF87 | IRQ_ENABLE | R/W |
| $BF88–$BF8B | IRQ_ACK | W1C |
| $BF8C | IRQ_VECTOR | R |
| $BF8D | IRQ_CONTROL | R/W |
| $BF8E–$BF8F | Reserved | R=$FF, writes ignored |

32-bit little-endian bitmaps; bit 0 of first byte is source 0. CONTROL bit 0 globally enables IRQ; reserved bits read zero and ignore writes. ACK reads $FF in current RTL. VECTOR returns lowest-numbered enabled pending source or $FF, independent of global enable; reads have no side effects. Active-high CPU IRQ asserted iff global enable and any enabled pending source. CPU I flag remains independent. Reset clears event latches and enables; live level conditions may become pending immediately after reset. Event latches capture events even when masked; simultaneous set wins over ACK. Current RTL latches level inputs and reasserts pending while the condition persists; acknowledge after clearing the device condition. Multiple events on one bit coalesce; peripherals needing counts or per-sprite identity must retain separate status. Synchronize cross-clock events with lossless handshakes or equivalent. CPU clock enable must not gate controller.

## Sources
0 VBLANK event; 1 raster compare event; 2 keyboard FIFO nonempty level; 3 REU completion event; 4 blitter completion event; 5 sprite movement completion event; 6 sprite animation completion event; 7 sprite collision event; 8 audio buffer request level; 9–12 timers 0–3 event; 13 UART level; 14 expansion level; 15–31 reserved (zero until implemented). Timer register layout and peripheral-specific status TBD. NMI separate, reserved primarily for debugger/exception; sprite service migrated to VBLANK IRQ; NMI currently disconnected.

## KERNAL ABI
Fixed ROM IRQ entry preserves A/X/Y and bank selection; distinguish BRK via stacked status and handle separately. 32 RAM handler pointers (64 bytes), initialized to safe defaults. Proposed IRQ_INSTALL (A=source, X/Y=handler low/high), IRQ_ENABLE_SOURCE and IRQ_DISABLE_SOURCE (A=source), carry set for invalid source; install/enable API not implemented; handler table at $BBC0–$BBFF. Handler invoked via fixed-ROM trampoline, returns RTS, not RTI; dispatcher restores state and RTI. Handler responsible for clearing device condition or acknowledging event; event ACK should occur before servicing when safe. No nested IRQ by default. Handlers in fixed ROM or unbanked RAM; banked handlers require explicit safe trampoline. Bound dispatch work per entry; current default handler is RTS; masking unhandled level sources remains outstanding. Existing BASIC/KERNAL behavior and token IDs preserved.

Currently wired sources: 0 and 1 on both tops, 7 on browser only. Other sources are planned. Dispatcher acknowledges before invoking one handler per IRQ entry.

## Validation
Test all bits, masks, priority, global gate, simultaneous event/ACK, masked events, level reassertion, reset, reserved bits, BRK separation, register/bank preservation, CPU clock changes and DMA stalls, VBLANK sprite service, and concurrent sources. Verify IRQ latency and starvation under sustained high-priority requests. Timer allocation and optional NMI routing remain future design decisions.

## Phase 1 additions
IRQ_INSTALL $F009 (A source, X/Y address), IRQ_ENABLE_SOURCE $F00C and IRQ_DISABLE_SOURCE $F00F (A source). Carry set if source >=32; otherwise clear. A/X/Y may change; caller I flag preserved. Enable sets global gate, caller must CLI. Install does not clear pending or enable source. RESTORE NMI sets $BB84 only in BASIC bank 1; STOP polling or blocking keyboard read consumes request. This is safe deferred recovery, not unconditional recovery from a wedged CPU. Browser raw keycode $1C with strobe (Ctrl-backslash if forwarded); FPGA active-low externally debounced restore_n. Browser key forwarding and physical input unverified.

Timers: BF90+4*n (n=0..3), offsets 0/1 reload low/high, 2 control bit0 enable bit1 periodic (write reloads counter), 3 read count high/write reload strobe. Expiry after reload+1 CPU clocks; one-shot clears enable, periodic reloads. Sources 9–12. Pending W1C via IRQ_ACK. No low count read. Timer writes at expiry may still generate event.
