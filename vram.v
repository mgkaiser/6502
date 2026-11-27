`ifndef VRAM_H
`define VRAM_H

/*
 * VRAM: 64 KB of independent video memory.
 *
 * $0000-$EFFF and $F000-$FCFF are available for pixel/other video data.
 * The visible 256x240 8bpp framebuffer occupies $0000-$EFFF:
 *   pixel address = (y * 256) + x = {y[7:0], x[7:0]}
 *
 * $FD00-$FFFF is a 768-byte, 256-entry RGB palette:
 *   palette entry N: $FD00 + (N * 3) = red
 *                    $FD01 + (N * 3) = green
 *                    $FD02 + (N * 3) = blue
 *
 * Pixel and palette reads are asynchronous so the color corresponds
 * directly to the current hsync_generator hpos/vpos coordinates.
 * The memory is initialized for simulation; a CPU write port can be
 * added when the VRAM address map is defined.
 */
module VRAM(pixel_x, pixel_y, rgb);

  input [7:0] pixel_x;
  input [7:0] pixel_y;
  output [23:0] rgb;

  reg [7:0] mem [0:65535];

  wire [15:0] pixel_addr = {pixel_y, pixel_x};
  wire [7:0] pixel_index = mem[pixel_addr];
  wire [15:0] palette_addr =
      16'hFD00 + ({8'b0, pixel_index} * 16'd3);

  assign rgb[23:16] = mem[palette_addr];
  assign rgb[15:8]  = mem[palette_addr + 16'd1];
  assign rgb[7:0]   = mem[palette_addr + 16'd2];

  integer i;
  integer red;
  integer green;
  integer blue;
  reg [31:0] lfsr;

  initial begin
    // Fill all non-palette VRAM with deterministic pseudo-random bytes.
    // This covers the visible framebuffer and leaves the remaining
    // lower-address space initialized for future video features.
    lfsr = 32'h1ACE_B00C;
    for (i = 0; i < 16'hFD00; i = i + 1) begin
      lfsr = {lfsr[30:0],
              lfsr[31] ^ lfsr[21] ^ lfsr[1] ^ lfsr[0]};
      mem[i] = lfsr[31:24];
    end

    // Smooth six-stage color wheel: red -> yellow -> green -> cyan
    // -> blue -> magenta -> red. Palette bytes are stored RGB-interleaved.
    for (i = 0; i < 256; i = i + 1) begin
      if (i < 43) begin
        red   = 255;
        green = (i * 255) / 42;
        blue  = 0;
      end else if (i < 86) begin
        red   = 255 - ((i - 43) * 255) / 42;
        green = 255;
        blue  = 0;
      end else if (i < 129) begin
        red   = 0;
        green = 255;
        blue  = ((i - 86) * 255) / 42;
      end else if (i < 172) begin
        red   = 0;
        green = 255 - ((i - 129) * 255) / 42;
        blue  = 255;
      end else if (i < 215) begin
        red   = ((i - 172) * 255) / 42;
        green = 0;
        blue  = 255;
      end else begin
        red   = 255;
        green = 0;
        blue  = 255 - ((i - 215) * 255) / 40;
      end

      mem[16'hFD00 + (i * 3)]     = red[7:0];
      mem[16'hFD00 + (i * 3) + 1] = green[7:0];
      mem[16'hFD00 + (i * 3) + 2] = blue[7:0];
    end
  end

endmodule

`endif
