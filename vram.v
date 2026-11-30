`ifndef VRAM_H
`define VRAM_H

/*
 * 256 KiB dual-port video RAM.
 *
 * Display port:
 *   256x240 8bpp framebuffer at $0000-$EFFF, addressed as {y,x}.
 *   Palette at $3FD00-$3FFFF: 256 RGB entries, three bytes per entry.
 *
 * CPU port:
 *   Independent byte-wide read/write port addressed by cpu_addr.
 *   Reads are synchronous; writes occur on the rising clock edge.
 */
module VRAM(clk, reset, display_mode, pixel_x, pixel_y, rgb,
            cpu_addr, cpu_din, cpu_dout, cpu_we, cpu_re);

  input clk, reset;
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
  // Tile mode reuses bitmap memory: five 32x30 maps and 256 8x8 glyphs.
  // Map rows are 32 bytes; glyph rows are one byte, MSB leftmost.
  wire [17:0] tile_offset = {8'b0, pixel_y[7:3], pixel_x[7:3]};
  wire [7:0] character = mem[tile_offset];
  wire [7:0] foreground = mem[18'h00400 + tile_offset];
  wire [7:0] background = mem[18'h00800 + tile_offset];
  wire [17:0] glyph_addr = 18'h01800 + {7'b0, character, pixel_y[2:0]};
  wire [7:0] glyph_row = mem[glyph_addr];
  wire glyph_bit = glyph_row[3'd7 - pixel_x[2:0]];
  // 2bpp pairs are MSB first; ignore x bit 0 to double pixel width.
  wire [1:0] glyph_pair = (glyph_row >> {~pixel_x[2:1], 1'b0});
  wire [7:0] color2 = mem[18'h00C00 + tile_offset];
  wire [7:0] color3 = mem[18'h01000 + tile_offset];
  wire [7:0] multi_index =
      (glyph_pair == 2'd0) ? background :
      (glyph_pair == 2'd1) ? foreground :
      (glyph_pair == 2'd2) ? color2 : color3;
  wire [7:0] pixel_index =
      (display_mode == 2'd1) ? (glyph_bit ? foreground : background) :
      (display_mode == 2'd2) ? multi_index : mem[pixel_addr];
  // Descriptor flags are cleared on reset; all other VRAM remains untouched.
  // Parallel sprite compositor, lower descriptor number wins.
  reg [7:0] composite_index;
  integer s;
  reg [17:0] desc, ptr;
  reg [7:0] sx, sy, flags, bits;
  reg [8:0] dx, dy;
  reg [2:0] gx, gy;
  reg [1:0] code;
  always @* begin
    composite_index = pixel_index;
    desc = 0; ptr = 0; sx = 0; sy = 0; flags = 0;
    bits = 0; dx = 0; dy = 0; gx = 0; gy = 0; code = 0;
    for (s = 63; s >= 0; s = s - 1) begin
      desc = 18'h0FF00 + {8'b0, s[5:0], 4'b0};
      sx = mem[desc];
      sy = mem[desc + 18'd1];
      flags = mem[desc + 18'd5];
      dx = {1'b0,pixel_x} - {1'b0,sx};
      dy = {1'b0,pixel_y} - {1'b0,sy};
      if (flags[0] && dx < (flags[1] ? 9'd16 : 9'd8)
                   && dy < (flags[2] ? 9'd16 : 9'd8)) begin
        gx = flags[1] ? dx[3:1] : dx[2:0];
        gy = flags[2] ? dy[3:1] : dy[2:0];
        ptr = {mem[desc+18'd4][1:0],mem[desc+18'd3],mem[desc+18'd2]};
        bits = mem[ptr + {15'b0,gy}];
        if (flags[3])
          code = bits[{~gx[2:1],1'b0} +: 2];
        else
          code = {1'b0,bits[3'd7-gx]};
        if (code != 0)
          composite_index = mem[desc + 18'd5 + {16'b0,code}];
      end
    end
  end
  wire [17:0] palette_addr =
      18'h3FD00 + ({10'b0, composite_index} * 18'd3);

  assign rgb[23:16] = mem[palette_addr];
  assign rgb[15:8]  = mem[palette_addr + 18'd1];
  assign rgb[7:0]   = mem[palette_addr + 18'd2];

  // Synchronous CPU access port. The display port remains independent.
  integer r;
  always @(posedge clk) begin
    if (reset) begin
      for (r = 0; r < 64; r = r + 1)
        mem[18'h0FF05 + r*16] <= 0;
    end else if (cpu_we)
      mem[cpu_addr] <= cpu_din;
    if (cpu_re)
      cpu_dout <= mem[cpu_addr];
  end


endmodule

`endif
