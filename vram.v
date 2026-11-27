`ifndef VRAM_H
`define VRAM_H

/*
 * 64 KB dual-port video RAM.
 *
 * Display port:
 *   256x240 8bpp framebuffer at $0000-$EFFF, addressed as {y,x}.
 *   Palette at $FD00-$FFFF: 256 RGB entries, three bytes per entry.
 *
 * CPU port:
 *   Independent byte-wide read/write port addressed by cpu_addr.
 *   Reads are synchronous; writes occur on the rising clock edge.
 */
module VRAM(clk, pixel_x, pixel_y, rgb,
            cpu_addr, cpu_din, cpu_dout, cpu_we, cpu_re);

  input clk;
  input [7:0] pixel_x;
  input [7:0] pixel_y;
  output [23:0] rgb;

  input [15:0] cpu_addr;
  input [7:0] cpu_din;
  output reg [7:0] cpu_dout;
  input cpu_we;
  input cpu_re;

  reg [7:0] mem [0:65535];

  // Asynchronous display read port.
  wire [15:0] pixel_addr = {pixel_y, pixel_x};
  wire [7:0] pixel_index = mem[pixel_addr];
  wire [15:0] palette_addr =
      16'hFD00 + ({8'b0, pixel_index} * 16'd3);

  assign rgb[23:16] = mem[palette_addr];
  assign rgb[15:8]  = mem[palette_addr + 16'd1];
  assign rgb[7:0]   = mem[palette_addr + 16'd2];

  // Synchronous CPU access port. The display port remains independent.
  always @(posedge clk) begin
    if (cpu_we)
      mem[cpu_addr] <= cpu_din;
    if (cpu_re)
      cpu_dout <= mem[cpu_addr];
  end


endmodule

`endif
