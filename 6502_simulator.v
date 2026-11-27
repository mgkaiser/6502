`include "hvsync_generator.v"
`include "ALU.v"
`include "cpu_65c02.v"
`include "ram.v"
`include "rom.v"
`include "vram.v"

module top(clk, reset, hsync, vsync, rgb);

  parameter ROM_LOAD_FILE = 1;
  parameter ROM_INIT_FILE = "rom.hex";

  input clk, reset;
  output hsync, vsync;
  output [23:0] rgb;

  wire display_on;
  wire [8:0] hpos;
  wire [8:0] vpos;
  wire frame_start = (hpos == 9'd0) && (vpos == 9'd0);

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
  wire [7:0] vram_cpu_data;

  // VRAM address pointer and byte-advance register.
  reg [15:0] vram_address;
  reg [7:0] vram_advance;
  wire [15:0] vram_increment =
      (vram_advance == 8'h00) ? 16'd256 : {8'h00, vram_advance};

  wire [7:0] io_read_data;
  assign io_read_data =
      (addr_bus == 16'h7FF0) ? vram_address[7:0] :
      (addr_bus == 16'h7FF1) ? vram_address[15:8] :
      (addr_bus == 16'h7FF2) ? 8'h00 :
      (addr_bus == 16'h7FF3) ? vram_cpu_data :
      (addr_bus == 16'h7FF4) ? vram_advance :
                               8'hFF;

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
    .D(8),
    .LOAD_FILE(ROM_LOAD_FILE)
  ) rom (
    .clk(clk),
    .addr(addr_bus[14:0]),
    .dout(rom_data)
  );

  // I/O register writes and VRAM data accesses are performed on
  // phi2 rising edges. CPU read data is captured on the following
  // falling edge by the 65C02 core.
  always @(posedge clk or posedge reset) begin
    if (reset) begin
      vram_address <= 16'h0000;
      vram_advance <= 8'h01;
    end else if (io_select && write_enable) begin
      case (addr_bus)
        16'h7FF0: vram_address[7:0]  <= data_bus_out;
        16'h7FF1: vram_address[15:8] <= data_bus_out;
        16'h7FF2: ; // Reserved high byte; always reads as zero.
        16'h7FF3: vram_address      <= vram_address + vram_increment;
        16'h7FF4: vram_advance       <= data_bus_out;
        default: ;
      endcase
    end else if (io_select && !write_enable &&
                 addr_bus == 16'h7FF3) begin
      // A data-port read consumes one byte and advances the pointer.
      vram_address <= vram_address + vram_increment;
    end
  end

  wire vram_cpu_write = io_select && write_enable &&
                        (addr_bus == 16'h7FF3);
  wire vram_cpu_read = io_select && !write_enable &&
                       (addr_bus == 16'h7FF3);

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
    .pixel_x(hpos[7:0]),
    .pixel_y(vpos[7:0]),
    .frame_start(frame_start),
    .rgb(vram_rgb),
    .cpu_addr(vram_address),
    .cpu_din(data_bus_out),
    .cpu_dout(vram_cpu_data),
    .cpu_we(vram_cpu_write),
    .cpu_re(vram_cpu_read)
  );

  assign rgb = display_on ? vram_rgb : 24'h000000;

endmodule
