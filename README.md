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

The 256-entry palette is initialized as a smooth six-stage RGB color-wheel
gradient. The framebuffer is initialized as eight horizontal rainbow bands,
each 30 pixels high. The display read address applies a vertical scroll offset
that advances by one row at the start of each video frame, making the bands
roll upward continuously. The scroll wraps at 240 rows. The top-level `rgb`
output is 24 bits wide and is black during blanking.

The display read port is asynchronous. The CPU read port is synchronous and
the CPU write port updates VRAM on the clock edge.

## ROM image

`ROM_sync` is a 32 KB synchronous ROM. By default it is filled with 65C02
NOP (`$EA`) instructions, with the NMI, reset, and IRQ/BRK vectors pointing
to `$8000`.

To load a program, provide a 32 KB `$readmemh`-format file and set the top
module parameters:

- `ROM_LOAD_FILE = 1`
- `ROM_INIT_FILE = "your_image.hex"`

The first byte in the file is mapped to CPU address `$8000`; the final six
bytes contain the vectors at `$FFFA-$FFFF`. The reset vector at `$FFFC/$FFFD`
should contain the little-endian address at which execution should begin.


## Building the program ROM

The startup example is maintained in program.asm. Run:

    python3 build_rom.py

The assembler script generates the 32 KB rom.hex image loaded by
ROM_sync. It supports the directives and instruction modes used by this
sample. Unused ROM bytes are filled with NOP ($EA).

The demo program idles at $8000 while the video RAM initializes the palette
and rainbow-band framebuffer and the video hardware scrolls the image upward.
The NMI, reset, and IRQ/BRK vectors at CPU addresses $FFFA-$FFFF all contain
the little-endian address $8000.

The top-level module defaults ROM_LOAD_FILE to 1 and loads rom.hex
through $readmemh. Set ROM_LOAD_FILE=0 to use the fallback NOP ROM.
