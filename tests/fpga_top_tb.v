`timescale 1ns/1ps
`include "6502_fpga.v"
// Exercise the actual board-facing top, with phase-related system and
// renderer clocks. No physical SD card or keyboard is modeled here.
module fpga_top_tb;
  reg clk=0,fast_clk=0,reset=1;
  wire hsync,vsync,sd_cs_n,sd_sclk,sd_mosi;
  wire [31:0] rgb;
  always #20 clk=~clk;
  always #5 fast_clk=~fast_clk;
  top_fpga dut(.clk(clk),.fast_clk(fast_clk),.reset(reset),
    .hsync(hsync),.vsync(vsync),.rgb(rgb),.sd_cs_n(sd_cs_n),
    .sd_sclk(sd_sclk),.sd_mosi(sd_mosi),.sd_miso(1'b1),.restore_n(1'b1));
  integer rom_fetches=0,hsync_edges=0;
  always @(posedge clk)
    if(!reset && dut.cpu_access===1'b1 && dut.sync===1'b1 &&
       dut.addr_bus[15:14]===2'b11) rom_fetches=rom_fetches+1;
  always @(posedge hsync)
    if(!reset) hsync_edges=hsync_edges+1;
  initial begin
    repeat(10) @(negedge clk);
    reset=0;
    repeat(4*309*3) @(negedge clk);
    if(rom_fetches==0 || hsync_edges<2)
      $fatal(1,"FPGA top idle: ROM fetches=%0d horizontal syncs=%0d",rom_fetches,hsync_edges);
    $display("PASS FPGA top clock/reset, ROM instruction fetches and horizontal sync (%0d fetches, %0d syncs)",rom_fetches,hsync_edges);
    $finish;
  end
  initial begin #2000000;$fatal(1,"FPGA top timeout");end
endmodule
