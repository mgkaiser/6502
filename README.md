# 65C02 simulator

## Program memory map

The 65C02 has a 64 KB program address space split evenly between RAM and ROM:

| CPU address range | Size | Device | Access |
|---|---:|---|---|
| `$0000-$7FFF` | 32 KB | `RAM_sync` | Read/write |
| `$8000-$FFFF` | 32 KB | `ROM_sync` | Read-only |

The top-level module decodes program memory using `addr_bus[15]`. The lower
15 address bits select a byte within either memory device.

## Video memory

Video RAM is a separate 64 KB memory in `vram.v`; it is not currently mapped
into the 65C02 program address space. The video timing generator supplies
`hpos` and `vpos`, which directly address the 8bpp framebuffer.

| VRAM address range | Size | Purpose |
|---|---:|---|
| `$0000-$EFFF` | 61,440 bytes | 256 x 240 visible pixels, 8bpp |
| `$F000-$FCFF` | 3,328 bytes | Reserved for future video use |
| `$FD00-$FFFF` | 768 bytes | 256-entry RGB palette |

The pixel address is row-major: `{vpos[7:0], hpos[7:0]}`. Each pixel byte is
an 8-bit palette index. Palette entries are three consecutive bytes in
red/green/blue order, with 8 bits per channel:

- Red: `$FD00 + (index * 3)`
- Green: `$FD01 + (index * 3)`
- Blue: `$FD02 + (index * 3)`

The palette is preloaded with a six-stage color-wheel gradient. The
non-palette VRAM region is preloaded with deterministic pseudo-random data.
The top-level `rgb` output is 24 bits wide (8 bits each for red, green, and
blue) and is forced to black during horizontal/vertical blanking.

The video RAM currently has a display read path only. A CPU write/access port
can be added when the desired VRAM mapping in the 65C02 address space is
defined.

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
