`include "spi_controller.v"
`include "sd_card_sim.v"
`include "ALU.v"
`include "cpu_65c02.v"
`include "ram.v"
`include "rom.v"
`include "video_chip.v"
`include "keyboard.v"

module top(clk, reset, hsync, vsync, rgb, keycode, keystrobe);
  input [7:0] keycode;
  output keystrobe;

  input clk, reset;
  output hsync, vsync;
  output [31:0] rgb;

  // 65C02 program memory bus.
  wire [15:0] addr_bus;
  wire [7:0] data_bus_in;
  wire [7:0] data_bus_out;
  wire write_enable;

  // Video I/O occupies the top 16 bytes of the RAM window.
  wire io_select = (addr_bus[15:4] == 12'h7FF);
  wire bank_ram = addr_bus[15] && !addr_bus[14] && (rom_bank == 8'h80 || rom_bank == 8'h81);
  wire ram_select = ~addr_bus[15] && !io_select;
  wire rom_select = addr_bus[15] && !bank_ram;

  wire [7:0] ram_data;
  wire [7:0] rom_data;
  reg [7:0] rom_bank;
  wire bank_select = addr_bus == 16'h7FFD;
  always @(posedge clk) begin
    if (reset) rom_bank <= 8'd0;
    else if (bank_select && write_enable) rom_bank <= data_bus_out;
  end
  wire [7:0] io_read_data, keyboard_data;
  wire keyboard_select = io_select && (addr_bus[3:0]>=4'd8 && addr_bus[3:0]<=4'd10);
  keyboard kbd(.clk(clk),.reset(reset),.keycode(keycode),.keystrobe(keystrobe),.cs(keyboard_select),.we(write_enable),.addr(addr_bus[1:0]),.din(data_bus_out),.dout(keyboard_data));

  wire spi_select = addr_bus == 16'h7FFB || addr_bus == 16'h7FFC;
  wire [7:0] spi_data;
  wire sd_cs_n, sd_sclk, sd_mosi, sd_miso;
  sd_card_sim card(.cs_n(sd_cs_n),.sclk(sd_sclk),.mosi(sd_mosi),.miso(sd_miso));
  spi_controller spi(.clk(clk),.reset(reset),.cs(spi_select),.we(write_enable),
    .addr(addr_bus==16'h7FFC),.din(data_bus_out),.dout(spi_data),
    .sd_cs_n(sd_cs_n),.sd_sclk(sd_sclk),.sd_mosi(sd_mosi),.sd_miso(sd_miso));
  // IO reads take priority over RAM; ROM occupies $8000-$FFFF.
  assign data_bus_in = rom_select ? rom_data :
                       bank_select ? rom_bank :
                       spi_select ? spi_data :
                       keyboard_select ? keyboard_data :
                       io_select  ? io_read_data :
                                    bank_ram ? bank_ram_data : ram_data;

  wire [7:0] bank_ram_data;
  RAM_sync #(.A(15), .D(8)) expansion_ram (
    .clk(clk), .addr({rom_bank[0],addr_bus[13:0]}),
    .din(data_bus_out), .dout(bank_ram_data), .we(write_enable && bank_ram)
  );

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
    .dout(rom_data),
    .bank(rom_bank[2:0])
  );

  wire ready = 1'b1;
  wire nmi, irq, irq_ack;
  wire sync;

  cpu_65c02 cpu (
    .phi2(clk),
    .reset(reset),
    .AB(addr_bus),
    .DI_s1(data_bus_in),
    .DO(data_bus_out),
    .WE(write_enable),
    .IRQ(irq),
    .IRQ_ACK(irq_ack),
    .NMI(nmi),
    .RDY(ready),
    .SYNC(sync)
  );

  video_chip video (
    .clk(clk),
    .reset(reset),
    .cs(io_select && !keyboard_select && !bank_select && !spi_select),
    .reg_addr(addr_bus[3:0]),
    .we(write_enable),
    .din(data_bus_out),
    .dout(io_read_data),
    .hsync(hsync),
    .vsync(vsync),
    .rgb(rgb),
    .nmi(nmi),
    .irq(irq),
    .irq_ack(irq_ack)
  );

endmodule
