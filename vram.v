`ifndef VRAM_H
`define VRAM_H

/*
 * 256 KiB dual-port video RAM.
 *
 * Display port:
 *   256x240 8bpp framebuffer at $0000-$EFFF, addressed as {y,x}.
 *   Palette at $FD00-$FFFF: 256 RGB entries, three bytes per entry.
 *
 * CPU port:
 *   Independent byte-wide read/write port addressed by cpu_addr.
 *   Reads are synchronous; writes occur on the rising clock edge.
 */
module VRAM(clk, display_mode, pixel_x, pixel_y, rgb,
            cpu_addr, cpu_din, cpu_dout, cpu_we, cpu_re);

  input clk;
  input [1:0] display_mode;
  input [7:0] pixel_x;
  input [7:0] pixel_y;
  output [23:0] rgb;

  input [17:0] cpu_addr;
  input [7:0] cpu_din;
  output reg [7:0] cpu_dout;
  input cpu_we;
  input cpu_re;

  reg [7:0] mem [0:262143];

  // Asynchronous display read port.
  wire [17:0] pixel_addr = {2'b00, pixel_y, pixel_x};
  // Tile mode reuses bitmap memory: three 32x30 maps and 256 8x8 glyphs.
  // Map rows are 32 bytes; glyph rows are one byte, MSB leftmost.
  wire [17:0] tile_offset = {8'b0, pixel_y[7:3], pixel_x[7:3]};
  wire [7:0] character = mem[tile_offset];
  wire [7:0] foreground = mem[18'h00400 + tile_offset];
  wire [7:0] background = mem[18'h00800 + tile_offset];
  wire [17:0] glyph_addr = 18'h01000 + {7'b0, character, pixel_y[2:0]};
  wire [7:0] glyph_row = mem[glyph_addr];
  wire glyph_bit = glyph_row[3'd7 - pixel_x[2:0]];
  // 2bpp pairs are MSB first; ignore x bit 0 to double pixel width.
  wire [1:0] glyph_pair = (glyph_row >> {~pixel_x[2:1], 1'b0});
  wire [7:0] color2 = mem[18'h00C00 + tile_offset];
  wire [7:0] color3 = mem[18'h01800 + tile_offset];
  wire [7:0] multi_index =
      (glyph_pair == 2'd0) ? background :
      (glyph_pair == 2'd1) ? foreground :
      (glyph_pair == 2'd2) ? color2 : color3;
  wire [7:0] pixel_index =
      (display_mode == 2'd1) ? (glyph_bit ? foreground : background) :
      (display_mode == 2'd2) ? multi_index : mem[pixel_addr];
  wire [17:0] palette_addr =
      18'h0FD00 + ({10'b0, pixel_index} * 18'd3);

  assign rgb[23:16] = mem[palette_addr];
  assign rgb[15:8]  = mem[palette_addr + 18'd1];
  assign rgb[7:0]   = mem[palette_addr + 18'd2];

  // Synchronous CPU access port. The display port remains independent.
  always @(posedge clk) begin
    if (cpu_we)
      mem[cpu_addr] <= cpu_din;
    if (cpu_re)
      cpu_dout <= mem[cpu_addr];
  end


endmodule

`endif
