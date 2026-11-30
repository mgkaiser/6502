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
module VRAM(clk, reset, display_mode, pixel_x, pixel_y, raster_x, raster_y, rgb, bitmap_base, char_base, fg_base, bg_base, color2_base, color3_base, glyph_base, scroll_x, scroll_y, map_width, map_height,
            cpu_addr, cpu_din, cpu_dout, cpu_we, cpu_re);

  input clk, reset;
  input [17:0] bitmap_base;
  input [17:0] char_base;
  input [17:0] fg_base;
  input [17:0] bg_base;
  input [17:0] color2_base;
  input [17:0] color3_base;
  input [17:0] glyph_base;
  input [10:0] scroll_x, scroll_y;
  input [7:0] map_width, map_height;
  input [1:0] display_mode;
  input [7:0] pixel_x;
  input [7:0] pixel_y;
  input [8:0] raster_x, raster_y;
  output [23:0] rgb;

  input [17:0] cpu_addr;
  input [7:0] cpu_din;
  output reg [7:0] cpu_dout;
  input cpu_we;
  input cpu_re;

  reg [7:0] mem [0:262143];

  // Asynchronous display read port.
  wire [11:0] world_x = {1'b0,scroll_x}+{4'b0,pixel_x};
  wire [11:0] world_y = {1'b0,scroll_y}+{4'b0,pixel_y};
  wire [7:0] bx = world_x[7:0];
  wire [7:0] by = world_y % 12'd240;
  wire [17:0] pixel_addr = bitmap_base + {2'b0,by,bx};
  wire [8:0] tx = (world_x >> 3) % (map_width == 0 ? 9'd256 : {1'b0,map_width});
  wire [8:0] ty = (world_y >> 3) % (map_height == 0 ? 9'd256 : {1'b0,map_height});
  // Tile mode reuses bitmap memory: five 32x30 maps and 256 8x8 glyphs.
  // Map rows are 32 bytes; glyph rows are one byte, MSB leftmost.
  wire [17:0] tile_offset = ty * (map_width == 0 ? 9'd256 : {1'b0,map_width}) + tx;
  wire [7:0] character = mem[char_base + tile_offset];
  wire [7:0] foreground = mem[fg_base + tile_offset];
  wire [7:0] background = mem[bg_base + tile_offset];
  wire [17:0] glyph_addr = glyph_base + {7'b0, character, world_y[2:0]};
  wire [7:0] glyph_row = mem[glyph_addr];
  wire glyph_bit = glyph_row[3'd7 - world_x[2:0]];
  // 2bpp pairs are MSB first; ignore x bit 0 to double pixel width.
  wire [1:0] glyph_pair = (glyph_row >> {~world_x[2:1], 1'b0});
  wire [7:0] color2 = mem[color2_base + tile_offset];
  wire [7:0] color3 = mem[color3_base + tile_offset];
  wire [7:0] multi_index =
      (glyph_pair == 2'd0) ? background :
      (glyph_pair == 2'd1) ? foreground :
      (glyph_pair == 2'd2) ? color2 : color3;
  wire [7:0] pixel_index =
      (display_mode == 2'd1) ? (glyph_bit ? foreground : background) :
      (display_mode == 2'd2) ? multi_index : mem[pixel_addr];
  // Ping-pong scanline overlay. Render next line while displaying this one.
  // 64 sprites * 4 clocks = 256 clocks, within the 309-clock raster.
  // Four adjacent pixels per clock; the buffer has four write ports.
  reg [7:0] sprite_pixels [0:511];
  reg [7:0] valid_pixels [0:511];
  reg [1:0] bank_ready;
  wire [8:0] next_y = raster_y == 9'd261 ? 9'd0 : raster_y + 9'd1;
  wire target_bank = next_y[0];
  wire [8:0] work = raster_x - 9'd1;
  wire [5:0] sprite_number = 6'd63 - work[7:2];
  wire [17:0] desc = 18'h3F900 + {8'b0, sprite_number, 4'b0};
  wire [7:0] sx = mem[desc];
  wire [7:0] sy = mem[desc + 18'd1];
  wire [7:0] flags = mem[desc + 18'd5];
  wire [8:0] dy = next_y - {1'b0, sy};
  wire [2:0] gy0 = flags[2] ? dy[3:1] : dy[2:0];
  wire [2:0] gy = flags[5] ? ~gy0 : gy0;
  wire [17:0] ptr = {mem[desc+18'd4][1:0], mem[desc+18'd3], mem[desc+18'd2]};
  wire [17:0] row_addr = ptr + {15'b0, gy};
  wire [7:0] bits = mem[row_addr];
  wire [7:0] sc1 = mem[desc+18'd6];
  wire [7:0] sc2 = mem[desc+18'd7];
  wire [7:0] sc3 = mem[desc+18'd8];
  wire active_sprite = flags[0] && next_y < 9'd240 &&
                       dy < (flags[2] ? 9'd16 : 9'd8);
  wire [7:0] composite_index =
      (bank_ready[raster_y[0]] && valid_pixels[{raster_y[0],pixel_x}][0])
      ? sprite_pixels[{raster_y[0], pixel_x}] : pixel_index;

  integer lane;
  integer clear_x;
  reg [3:0] offset;
  reg [8:0] dest;
  reg [2:0] gx;
  reg [1:0] code;
  always @(posedge clk) begin
    if (reset) begin
      bank_ready <= 0;
    end else if (raster_x == 0) begin
      for (clear_x = 0; clear_x < 256; clear_x = clear_x + 1)
        valid_pixels[{target_bank,clear_x[7:0]}] = 8'd0;
      bank_ready[target_bank] <= 1'b1;
    end else if (raster_x <= 9'd256 && active_sprite) begin
      // Descending sprite order: opaque lower-numbered sprites overwrite.
      for (lane = 0; lane < 4; lane = lane + 1) begin
        offset = {work[1:0], lane[1:0]};
        dest = {1'b0, sx} + {5'b0, offset};
        gx = flags[1] ? offset[3:1] : offset[2:0];
        if (flags[4]) gx = ~gx;
        code = flags[3] ? bits[{~gx[2:1],1'b0} +: 2] :
                          {1'b0, bits[3'd7-gx]};
        if (dest < 9'd256 && (flags[1] || !offset[3]) && code != 0) begin
          sprite_pixels[{target_bank,dest[7:0]}] =
              code == 2'd1 ? sc1 : code == 2'd2 ? sc2 : sc3;
          valid_pixels[{target_bank,dest[7:0]}] = 8'd1;
        end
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
        mem[18'h3F905 + r*16] = 0;
    end else if (cpu_we)
      mem[cpu_addr] <= cpu_din;
    if (cpu_re)
      cpu_dout <= mem[cpu_addr];
  end


endmodule

`endif
