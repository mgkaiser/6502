# 65C02 simulator

## Memory map

The CPU has a 64 KB address space split evenly between RAM and ROM:

| CPU address range | Size | Device | Access |
|---|---:|---|---|
| `$0000-$7FFF` | 32 KB | `RAM_sync` | Read/write |
| `$8000-$FFFF` | 32 KB | `ROM_sync` | Read-only |

The top-level module decodes the memory using `addr_bus[15]`. The lower 15
address bits select a byte within either memory device. CPU writes are enabled
only when RAM is selected; writes to the ROM window are ignored.

## ROM image

`ROM_sync` is synchronous and defaults to a 32 KB image filled with 65C02
NOP (`$EA`) instructions. Its NMI, reset, and IRQ/BRK vectors point to
`$8000`, so the default image is safe to run even when no program image is
loaded.

To load a program, provide a 32 KB `$readmemh`-format file and set the top
module parameters:

- `ROM_LOAD_FILE = 1`
- `ROM_INIT_FILE = "your_image.hex"`

The first byte in the file is mapped to CPU address `$8000`; the final six
bytes contain the vectors at `$FFFA-$FFFF`. The reset vector at `$FFFC/$FFFD`
should contain the little-endian address at which execution should begin.
