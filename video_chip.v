`ifndef VIDEO_CHIP_H
`define VIDEO_CHIP_H
`include "hvsync_generator.v"
`include "vram.v"

// CPU-facing video peripheral; register addresses are local offsets.
module video_chip(clk, reset, cs, reg_addr, we, din, dout, hsync, vsync, rgb);
  input clk, reset, cs, we;
  input [3:0] reg_addr;
  input [7:0] din;
  output [7:0] dout;
  output hsync, vsync;
  output [31:0] rgb;

  wire display_on;
  wire [8:0] hpos, vpos;
  wire [7:0] vram_cpu_data;

  // VRAM address pointer and byte-advance register.
  reg [17:0] vram_address;
  reg [7:0] vram_advance;
  reg [1:0] display_mode;
  wire [17:0] vram_increment =
      (vram_advance == 8'h00) ? 18'd256 : {10'b0, vram_advance};

  // Undefined registers read as $FF; writes are ignored.
  assign dout =
      (reg_addr == 4'd0) ? vram_address[7:0] :
      (reg_addr == 4'd1) ? vram_address[15:8] :
      (reg_addr == 4'd2) ? {6'b0, vram_address[17:16]} :
      (reg_addr == 4'd3) ? vram_cpu_data :
      (reg_addr == 4'd4) ? vram_advance :
      (reg_addr == 4'd5) ? {6'b0, display_mode} :
                               8'hFF;

  // I/O register writes and VRAM data accesses are performed on
  // phi2 rising edges. CPU read data is captured on the following
  // falling edge by the 65C02 core.
  always @(posedge clk or posedge reset) begin
    if (reset) begin
      vram_address <= 18'h00000;
      vram_advance <= 8'h01;
      display_mode <= 2'b00;
    end else if (cs && we) begin
      case (reg_addr)
        4'd0: vram_address[7:0]  <= din;
        4'd1: vram_address[15:8] <= din;
        4'd2: vram_address[17:16] <= din[1:0]; // Upper six bits ignored.
        4'd3: vram_address      <= vram_address + vram_increment;
        4'd4: vram_advance       <= din;
        4'd5: display_mode       <= din[1:0];
        default: ;
      endcase
    end else if (cs && !we &&
                 reg_addr == 4'd3) begin
      // A data-port read consumes one byte and advances the pointer.
      vram_address <= vram_address + vram_increment;
    end
  end

  wire vram_cpu_write = cs && we &&
                        (reg_addr == 4'd3);
  wire vram_cpu_read = cs && !we &&
                       (reg_addr == 4'd3);

  hvsync_generator hvsync_gen (
    .clk(clk),
    .reset(reset),
    .hsync(hsync),
    .vsync(vsync),
    .display_on(display_on),
    .hpos(hpos),
    .vpos(vpos)
  );

  wire [23:0] vram_rgb;
  VRAM vram (
    .clk(clk),
    .display_mode(display_mode),
    .pixel_x(hpos[7:0]),
    .pixel_y(vpos[7:0]),
    .rgb(vram_rgb),
    .cpu_addr(vram_address),
    .cpu_din(din),
    .cpu_dout(vram_cpu_data),
    .cpu_we(vram_cpu_write),
    .cpu_re(vram_cpu_read)
  );

  // Browser pixel format: opaque ABGR (0xFFBBGGRR).
  assign rgb = display_on
      ? {8'hFF, vram_rgb[7:0], vram_rgb[15:8], vram_rgb[23:16]}
      : 32'hFF000000;

endmodule
`endif
