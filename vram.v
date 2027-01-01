`ifndef VRAM_H
`define VRAM_H
`include "affine_scanout.v"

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
            scan_active,scan_config,scan_miss_toggle,cpu_addr, cpu_din, cpu_dout, cpu_we, cpu_re, split_line,split_mode,split_enable,collision_clear,collisions,collision_select,collision_any,blit_start,blit_fill,blit_src,blit_dst,blit_width,blit_height,blit_src_stride,blit_dst_stride,blit_value,blit_busy);
  input scan_active;
  input [119:0] scan_config;
  output scan_miss_toggle;
  assign scan_miss_toggle=1'b0;
  input [7:0] split_line;
 input [1:0] split_mode;
 input split_enable;
 input collision_clear;
 output [7:0] collisions;
  input [2:0] collision_select;
  output collision_any;
`ifdef MGK1_NO_SPRITES
  assign collisions=0;
  assign collision_any=0;
`else
  reg [7:0] collision_bytes [0:7];
  assign collisions = collision_bytes[collision_select];
  assign collision_any = (|collision_bytes[0]) | (|collision_bytes[1]) | (|collision_bytes[2]) | (|collision_bytes[3]) | (|collision_bytes[4]) | (|collision_bytes[5]) | (|collision_bytes[6]) | (|collision_bytes[7]);
`endif
 input blit_start,blit_fill;
 input [17:0] blit_src,blit_dst;
 input [15:0] blit_width,blit_height,blit_src_stride,blit_dst_stride;
 input [7:0] blit_value;
 output reg blit_busy;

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
  wire [11:0] wrapped_y = world_y % 12'd240;
  wire [7:0] by = wrapped_y[7:0];
  wire [17:0] pixel_addr = bitmap_base + {2'b0,by,bx};
  wire [8:0] map_w = map_width == 8'd0 ? 9'd256 : {1'b0,map_width};
  wire [8:0] tx = world_x[11:3] % map_w;
  wire [8:0] map_h = map_height == 8'd0 ? 9'd256 : {1'b0,map_height};
  wire [8:0] ty = world_y[11:3] % map_h;
  // Tile mode reuses bitmap memory: five 32x30 maps and 256 8x8 glyphs.
  // Map rows are 32 bytes; glyph rows are one byte, MSB leftmost.
  wire [17:0] tile_offset = {9'b0,ty} * {9'b0,map_w} + {9'b0,tx};
  wire [7:0] character = mem[char_base + tile_offset];
  wire [7:0] foreground = mem[fg_base + tile_offset];
  wire [7:0] background = mem[bg_base + tile_offset];
  wire [17:0] glyph_addr = glyph_base + {7'b0, character, world_y[2:0]};
  wire [7:0] glyph_row = mem[glyph_addr];
  wire glyph_bit = glyph_row[3'd7 - world_x[2:0]];
  // 2bpp pairs are MSB first; ignore x bit 0 to double pixel width.
  wire [7:0] shifted_glyph = glyph_row >> {~world_x[2:1], 1'b0};
  wire [1:0] glyph_pair = shifted_glyph[1:0];
  wire [7:0] color2 = mem[color2_base + tile_offset];
  wire [7:0] color3 = mem[color3_base + tile_offset];
  wire [7:0] multi_index =
      (glyph_pair == 2'd0) ? background :
      (glyph_pair == 2'd1) ? foreground :
      (glyph_pair == 2'd2) ? color2 : color3;
  wire [1:0] line_mode = split_enable && raster_y >= {1'b0,split_line} ? split_mode : display_mode;
  // Reference renderer latches the next row's parameters at line start.
  // Direct pixel-coordinate evaluation is for the asynchronous simulator;
  // the board renderer uses incremental adds on its independent fetch port.
  wire [8:0] scan_next_y=raster_y==9'd261 ? 9'd0:raster_y+9'd1;
  reg [8:0] scan_last_y;
  reg [127:0] scan_rows[0:1];
  reg [1:0] scan_valid;
  wire [17:0] scan_row_addr=scan_config[113:96]+{5'b0,scan_next_y,4'b0};
  integer sb;
  always @(posedge clk)begin
    if(reset)begin scan_last_y<=511;scan_valid<=0;end
    else if(raster_y!=scan_last_y)begin
      scan_last_y<=raster_y;
      scan_valid[scan_next_y[0]]<=scan_active&&scan_next_y<240;
      if(scan_active&&scan_next_y<240)
        for(sb=0;sb<16;sb=sb+1)
          scan_rows[scan_next_y[0]][sb*8+:8]<=mem[scan_row_addr+18'(sb)];
    end
  end
  wire [127:0] scan_row=scan_rows[raster_y[0]];
  wire signed [47:0] scan_u={{16{scan_row[31]}},scan_row[31:0]};
  wire signed [47:0] scan_v={{16{scan_row[63]}},scan_row[63:32]};
  wire signed [47:0] scan_du={{16{scan_row[95]}},scan_row[95:64]};
  wire signed [47:0] scan_dv={{16{scan_row[127]}},scan_row[127:96]};
  wire signed [47:0] scan_x=$signed({40'b0,pixel_x});
  wire scan_sample_valid;
  wire [17:0] scan_addr;
  mgk_texture_address scan_mapper(.u(scan_u+scan_x*scan_du),.v(scan_v+scan_x*scan_dv),
    .texture_base(scan_config[24+:24]),.width(scan_config[48+:16]),
    .height(scan_config[64+:16]),.stride(scan_config[80+:16]),.flags(scan_config[0+:8]),
    .valid(scan_sample_valid),.address(scan_addr));
  wire scan_opaque=scan_active&&scan_valid[raster_y[0]]&&scan_sample_valid&&
    (!scan_config[0]||mem[scan_addr]!=scan_config[8+:8]);
  wire [7:0] scan_color=scan_opaque?mem[scan_addr]:scan_config[16+:8];
  wire [7:0] pixel_index =
      (line_mode == 2'd1) ? (glyph_bit ? foreground : background) :
      (line_mode == 2'd2) ? multi_index : (line_mode==2'd3 ? scan_color:mem[pixel_addr]);
`ifdef MGK1_NO_SPRITES
  wire [7:0] composite_index=pixel_index;
`else
  // Ping-pong scanline overlay. Render next line while displaying this one.
  // 64 sprites * 4 clocks = 256 clocks, within the 309-clock raster.
  // Four adjacent pixels per clock; the buffer has four write ports.
  reg [7:0] sprite_pixels [0:511];
  reg [7:0] owner [0:511];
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
  wire bg_opaque = line_mode==2'd1 ? glyph_bit : line_mode==2'd2 ? glyph_pair!=2'd0 : line_mode==2'd3 ? scan_opaque : pixel_index!=8'd0;
  wire [7:0] composite_index =
      (bank_ready[raster_y[0]] && valid_pixels[{raster_y[0],pixel_x}][0] && !(valid_pixels[{raster_y[0],pixel_x}][1] && bg_opaque))
      ? sprite_pixels[{raster_y[0], pixel_x}] : pixel_index;

  reg [8:0] last_raster_x,last_raster_y;
  wire raster_step = raster_x != last_raster_x || raster_y != last_raster_y;
  always @(posedge clk) begin
    if(reset) begin last_raster_x<=9'h1ff;last_raster_y<=9'h1ff;end
    else begin last_raster_x<=raster_x;last_raster_y<=raster_y;end
  end
  integer lane;
  integer clear_x;
  reg [3:0] offset;
  reg [8:0] dest;
  reg [2:0] gx;
  reg [1:0] code;
  always @(posedge clk) begin
    if (reset || collision_clear) begin
      for (clear_x=0; clear_x<8; clear_x=clear_x+1) collision_bytes[clear_x] = 0;
    end
    if (reset) begin
      bank_ready <= 0;
    end else if (raster_step && raster_x == 0) begin
      for (clear_x = 0; clear_x < 256; clear_x = clear_x + 1)
        valid_pixels[{target_bank,clear_x[7:0]}] = 8'd0;
      bank_ready[target_bank] <= 1'b1;
    end else if (raster_step && raster_x <= 9'd256 && active_sprite) begin
      // Descending sprite order: opaque lower-numbered sprites overwrite.
      for (lane = 0; lane < 4; lane = lane + 1) begin
        offset = {work[1:0], lane[1:0]};
        dest = {1'b0, sx} + {5'b0, offset};
        gx = flags[1] ? offset[3:1] : offset[2:0];
        if (flags[4]) gx = ~gx;
        code = flags[3] ? bits[{~gx[2:1],1'b0} +: 2] :
                          {1'b0, bits[3'd7-gx]};
        if (dest < 9'd256 && (flags[1] || !offset[3]) && code != 0) begin
          if(valid_pixels[{target_bank,dest[7:0]}][0]) begin
            collision_bytes[sprite_number[5:3]] = collision_bytes[sprite_number[5:3]] | (8'h01 << sprite_number[2:0]);
            collision_bytes[owner[{target_bank,dest[7:0]}][5:3]] = collision_bytes[owner[{target_bank,dest[7:0]}][5:3]] | (8'h01 << owner[{target_bank,dest[7:0]}][2:0]);
          end
          owner[{target_bank,dest[7:0]}] = {2'b0,sprite_number};
          sprite_pixels[{target_bank,dest[7:0]}] =
              code == 2'd1 ? sc1 : code == 2'd2 ? sc2 : sc3;
          valid_pixels[{target_bank,dest[7:0]}] = {6'b0,flags[6],1'b1};
        end
      end
    end
  end
`endif
  wire [17:0] palette_addr =
      18'h3FD00 + ({10'b0, composite_index} * 18'd3);

  assign rgb[23:16] = mem[palette_addr];
  assign rgb[15:8]  = mem[palette_addr + 18'd1];
  assign rgb[7:0]   = mem[palette_addr + 18'd2];

  reg [17:0] bs,bd,bsrow,bdrow;
  reg [15:0] bxcount,bycount,bw,bh,bss,bds;
  reg bf;
  reg [7:0] bv;
  wire blit_step = blit_busy && !cpu_we && !cpu_re;
  always @(posedge clk) begin
    if(reset) blit_busy<=0;
    else if(blit_start && !blit_busy && blit_width!=0 && blit_height!=0) begin
      blit_busy<=1; bs<=blit_src; bd<=blit_dst; bsrow<=blit_src; bdrow<=blit_dst;
      bxcount<=0;bycount<=0;bw<=blit_width;bh<=blit_height;
      bss<=blit_src_stride;bds<=blit_dst_stride;bf<=blit_fill;bv<=blit_value;
    end else if(blit_step) begin
      if(bxcount==bw-16'd1) begin
        bxcount<=0;bycount<=bycount+16'd1;
        bsrow<=bsrow+{2'b0,bss};bdrow<=bdrow+{2'b0,bds};
        bs<=bsrow+{2'b0,bss};bd<=bdrow+{2'b0,bds};
        if(bycount==bh-16'd1) blit_busy<=0;
      end else begin bxcount<=bxcount+16'd1;bs<=bs+18'd1;bd<=bd+18'd1;end
    end
  end
  // Synchronous CPU access port. The display port remains independent.
  integer r;
  always @(posedge clk) begin
    if (reset) begin
      for (r = 0; r < 64; r = r + 1)
        mem[18'h3F905 + r*16] = 0;
    end else if (cpu_we)
      mem[cpu_addr] <= cpu_din;
    else if(blit_step) mem[bd] <= bf ? bv : mem[bs];
    if (cpu_re)
      cpu_dout <= mem[cpu_addr];
  end


endmodule

`endif
