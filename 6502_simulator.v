`include "hvsync_generator.v"
`include "ALU.v"
`include "cpu_65c02.v"
`include "ram.v"
`include "rom.v"
`include "vram.v"

module top(clk, reset, hsync, vsync, rgb);

  // Override these when loading a program ROM image.
  parameter ROM_LOAD_FILE = 0;
  parameter ROM_INIT_FILE = "rom.hex";

  input clk, reset;
  output hsync, vsync;
  // 8-bit red, green, and blue channels.
  output [23:0] rgb;

  wire display_on;
  wire [8:0] hpos;
  wire [8:0] vpos;

  // 65C02 program memory bus.
  wire [15:0] addr_bus;
  wire [7:0] data_bus_in;
  wire [7:0] data_bus_out;
  wire write_enable;

  // Program address map:
  //   $0000-$7FFF : 32 KB program RAM
  //   $8000-$FFFF : 32 KB program ROM
  wire ram_select = ~addr_bus[15];
  wire rom_select =  addr_bus[15];

  wire [7:0] ram_data;
  wire [7:0] rom_data;

  // The CPU's internal clock is inverted from phi2. RAM/ROM read
  // data is registered on clk's rising edge; the CPU captures DI_s1
  // on the following falling edge (its internal rising edge).
  assign data_bus_in = rom_select ? rom_data : ram_data;

  // 32 KB of read/write program RAM at $0000-$7FFF.
  RAM_sync #(
    .A(15),
    .D(8)
  ) ram (
    .clk(clk),
    .addr(addr_bus[14:0]),
    .din(data_bus_out),
    .dout(ram_data),
    .we(write_enable && ram_select)
  );

  // 32 KB of read-only program ROM at $8000-$FFFF.
  ROM_sync #(
    .A(15),
    .D(8),
    .LOAD_FILE(ROM_LOAD_FILE),
    .INIT_FILE(ROM_INIT_FILE)
  ) rom (
    .clk(clk),
    .addr(addr_bus[14:0]),
    .dout(rom_data)
  );

  // Tie inactive, active-low interrupt inputs high.
  wire ready = 1'b1;
  wire nmi = 1'b1;
  wire irq = 1'b1;
  wire sync;

  cpu_65c02 cpu (
    .phi2(clk),
    .reset(reset),
    .AB(addr_bus),
    .DI_s1(data_bus_in),
    .DO(data_bus_out),
    .WE(write_enable),
    .IRQ(irq),
    .NMI(nmi),
    .RDY(ready),
    .SYNC(sync)
  );

  // Video timing. hpos/vpos address one 256-byte row-major pixel line.
  hvsync_generator hvsync_gen (
    .clk(clk),
    .reset(reset),
    .hsync(hsync),
    .vsync(vsync),
    .display_on(display_on),
    .hpos(hpos),
    .vpos(vpos)
  );

  // Independent 64 KB video RAM. The pixel byte is a palette index;
  // the palette occupies the final 768 bytes of the VRAM address space.
  wire [23:0] vram_rgb;
  VRAM vram (
    .pixel_x(hpos[7:0]),
    .pixel_y(vpos[7:0]),
    .rgb(vram_rgb)
  );

  // Black outside the active 256x240 picture.
  assign rgb = display_on ? vram_rgb : 24'h000000;

endmodule
