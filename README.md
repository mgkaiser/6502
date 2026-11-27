# 65C02 simulator

## Program memory map

The 65C02 program address space is split between RAM, I/O, and ROM:

| CPU address range | Size | Device | Access |
|---|---:|---|---|
| `$0000-$7FEF` | 32,752 bytes | Program RAM | Read/write |
| `$7FF0-$7FF4` | 5 bytes | VRAM I/O registers | Read/write |
| `$7FF5-$7FFF` | 11 bytes | Program RAM | Read/write |
| `$8000-$FFFF` | 32 KB | Program ROM | Read-only |

The five I/O registers overlay the corresponding locations in the RAM
address window; accesses to those addresses go to the I/O registers instead
of the underlying RAM.

## VRAM I/O registers

The 65C02 accesses the independent 64 KB VRAM through a 16-bit address
pointer and a byte-wide data port:

| CPU address | Register | Meaning |
|---|---|---|
| `$7FF0` | Address L | VRAM address bits 7:0 |
| `$7FF1` | Address M | VRAM address bits 15:8 |
| `$7FF2` | Address H | Reserved; reads as zero, writes ignored |
| `$7FF3` | Data | Read or write VRAM at the current pointer |
| `$7FF4` | Advance | Pointer increment after each data access |

Write the low and middle address bytes before accessing the data register.
A data-port read or write accesses the byte at the current VRAM pointer and
then advances the pointer by the advance register. An advance value of zero
means 256 bytes. The address registers always report the current pointer,
including the value after an automatic advance. The pointer wraps at 64 KB.

The advance register resets to 1. The address pointer resets to zero.

## Video memory layout

VRAM is a separate 64 KB dual-port memory in `vram.v`. The video timing
generator supplies `hpos` and `vpos`, which address the framebuffer
directly.

| VRAM address range | Size | Purpose |
|---|---:|---|
| `$0000-$EFFF` | 61,440 bytes | 256 x 240 visible pixels, 8bpp |
| `$F000-$FCFF` | 3,328 bytes | Reserved |
| `$FD00-$FFFF` | 768 bytes | 256-entry RGB palette |

The pixel address is row-major: `{vpos[7:0], hpos[7:0]}`. Each pixel byte is
an 8-bit palette index. Palette entries are three consecutive bytes in
red/green/blue order, with 8 bits per channel:

- Red: `$FD00 + (index * 3)`
- Green: `$FD01 + (index * 3)`
- Blue: `$FD02 + (index * 3)`

The 6502 program initializes the 256-entry RGB palette and fills the
framebuffer with eight horizontal colour bands. It then redraws the 240-row
framebuffer with a one-row offset on each pass, creating a software-driven
upward scroll. The palette uses a smooth six-stage RGB colour-wheel gradient.
The top-level `rgb` output is 32-bit ABGR (`0xFFBBGGRR`), with alpha
always $FF (fully opaque), including black during blanking.

The display read port is asynchronous. The CPU read port is synchronous and
the CPU write port updates VRAM on the clock edge.

## Building the demo in 8bitworkshop

Select `6502_simulator.v` as the main Verilog file. `rom.v` embeds the NANOASM source using `__asm` and `__endasm` to initialize the ROM array. `program.asm` is retained as a separate source copy; changes must currently be synchronized into the inline block. No `$readmemh` or `.module` directive is used in the build.

Reset enters `$8000`; NMI and IRQ/BRK execute RTI at `$8500` and `$8501`. The ROM padding is explicit to keep the vectors at `$FFFA-$FFFF`.
