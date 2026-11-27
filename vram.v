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
module VRAM(clk, pixel_x, pixel_y, frame_start, rgb,
            cpu_addr, cpu_din, cpu_dout, cpu_we, cpu_re);

  input clk;
  input [7:0] pixel_x;
  input [7:0] pixel_y;
  input frame_start;
  output [23:0] rgb;

  input [15:0] cpu_addr;
  input [7:0] cpu_din;
  output reg [7:0] cpu_dout;
  input cpu_we;
  input cpu_re;

  reg [7:0] mem [0:65535];

  // Scroll the framebuffer upward by one row per video frame.
  // The source row wraps at the 240-line visible framebuffer height.
  reg [7:0] scroll_y;
  wire [8:0] scroll_sum = {1'b0, pixel_y} + {1'b0, scroll_y};
  wire [7:0] source_y =
      (scroll_sum >= 9'd240) ? (scroll_sum - 9'd240) : scroll_sum[7:0];

  always @(posedge clk) begin
    if (frame_start) begin
      if (scroll_y == 8'd239)
        scroll_y <= 8'd0;
      else
        scroll_y <= scroll_y + 8'd1;
    end
  end

  // Asynchronous display read port.
  wire [15:0] pixel_addr = {source_y, pixel_x};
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

  integer i;
  integer red;
  integer green;
  integer blue;
  integer x;
  integer y;
  integer band;
  reg [31:0] lfsr;

  initial begin
    scroll_y = 8'd0;

    // Deterministic initialization of the complete framebuffer.
    // Eight horizontal rainbow bands, each 30 pixels high.
    for (y = 0; y < 240; y = y + 1) begin
      band = y / 30;
      for (x = 0; x < 256; x = x + 1)
        mem[(y * 256) + x] = band * 32;
    end

    // Fill the unused region with deterministic data.
    lfsr = 32'h1ACE_B00C;
    for (i = 0; i < 16'hFD00; i = i + 1) begin
      lfsr = {lfsr[30:0],
              lfsr[31] ^ lfsr[21] ^ lfsr[1] ^ lfsr[0]};
      mem[i] = lfsr[31:24];
    end

    // Six-stage color wheel: red -> yellow -> green -> cyan ->
    // blue -> magenta -> red. Palette bytes are RGB-interleaved.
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
