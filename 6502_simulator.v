`include "hvsync_generator.v"
`include "ALU.v"
`include "cpu_65c02.v"
`include "ram.v"
`include "rom.v"

module top(clk, reset, hsync, vsync, rgb);

  // Override these when loading a program ROM image.
  parameter ROM_LOAD_FILE = 0;
  parameter ROM_INIT_FILE = "rom.hex";

  input clk, reset;
  output hsync, vsync;
  output [2:0] rgb;

  wire display_on;
  wire [8:0] hpos;
  wire [8:0] vpos;

  // 65C02 memory bus.
  wire [15:0] addr_bus;
  wire [7:0] data_bus_in;
  wire [7:0] data_bus_out;
  wire write_enable;

  // Address decode:
  //   $0000-$7FFF : 32 KB RAM
  //   $8000-$FFFF : 32 KB ROM
  wire ram_select = ~addr_bus[15];
  wire rom_select =  addr_bus[15];

  wire [7:0] ram_data;
  wire [7:0] rom_data;

  // The CPU's internal clock is inverted from phi2. RAM/ROM read
  // data is registered on clk's rising edge; the CPU captures DI_s1
  // on the following falling edge (its internal rising edge).
  assign data_bus_in = rom_select ? rom_data : ram_data;

  // Exactly 32 KB of read/write RAM at $0000-$7FFF.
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

  // Exactly 32 KB of read-only ROM at $8000-$FFFF.
  // By default the ROM is filled with NOPs and reset/interrupt vectors
  // point to $8000. Set LOAD_FILE=1 and INIT_FILE to load a program image.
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

  // Existing video timing and test pattern, unchanged.
  hvsync_generator hvsync_gen (
    .clk(clk),
    .reset(reset),
    .hsync(hsync),
    .vsync(vsync),
    .display_on(display_on),
    .hpos(hpos),
    .vpos(vpos)
  );

  wire r = display_on && hpos[4];
  wire g = display_on && vpos[4];
  wire b = display_on && hpos[0];
  assign rgb = {b, g, r};

endmodule
