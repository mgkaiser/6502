`include "ALU.v"
`include "cpu_65c02.v"
`include "ram.v"
`include "rom.v"
`include "video_chip.v"

module top(clk, reset, hsync, vsync, rgb);

  input clk, reset;
  output hsync, vsync;
  output [31:0] rgb;

  // 65C02 program memory bus.
  wire [15:0] addr_bus;
  wire [7:0] data_bus_in;
  wire [7:0] data_bus_out;
  wire write_enable;

  // I/O registers occupy $7FF0-$7FF4, overlaying the top five
  // bytes of the program RAM window.
  wire io_select = (addr_bus >= 16'h7FF0) &&
                   (addr_bus <= 16'h7FF4);
  wire ram_select = ~addr_bus[15] && !io_select;
  wire rom_select = addr_bus[15];

  wire [7:0] ram_data;
  wire [7:0] rom_data;
  wire [7:0] io_read_data;

  // IO reads take priority over RAM; ROM occupies $8000-$FFFF.
  assign data_bus_in = rom_select ? rom_data :
                       io_select  ? io_read_data :
                                    ram_data;

  RAM_sync #(.A(15), .D(8)) ram (
    .clk(clk),
    .addr(addr_bus[14:0]),
    .din(data_bus_out),
    .dout(ram_data),
    .we(write_enable && ram_select)
  );

  ROM_sync #(
    .A(15),
    .D(8)
  ) rom (
    .clk(clk),
    .addr(addr_bus[14:0]),
    .dout(rom_data)
  );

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

  video_chip video (
    .clk(clk),
    .reset(reset),
    .cs(io_select),
    .reg_addr(addr_bus[2:0]),
    .we(write_enable),
    .din(data_bus_out),
    .dout(io_read_data),
    .hsync(hsync),
    .vsync(vsync),
    .rgb(rgb)
  );

endmodule
