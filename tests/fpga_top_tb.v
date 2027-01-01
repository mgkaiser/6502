`timescale 1ns/1ps
`include "6502_fpga.v"
// Exercise the actual board-facing top, with phase-related system and
// renderer clocks. Original ROM smoke followed by a tiny guest program
// exercising the real CPU address decode and keyboard handshake.
module fpga_top_tb;
  reg clk=0,fast_clk=0,reset=1;
  reg [7:0] keycode=0;
  reg restore_n=1;
  wire keystrobe;
  wire hsync,vsync,sd_cs_n,sd_sclk,sd_mosi;
  wire [31:0] rgb;
  always #20 clk=~clk;
  always #5 fast_clk=~fast_clk;
  top_fpga dut(.clk(clk),.fast_clk(fast_clk),.reset(reset),
    .hsync(hsync),.vsync(vsync),.rgb(rgb),.sd_cs_n(sd_cs_n),
    .sd_sclk(sd_sclk),.sd_mosi(sd_mosi),.sd_miso(1'b1),.restore_n(restore_n),.keycode(keycode),.keystrobe(keystrobe));
  integer rom_fetches=0,hsync_edges=0;
  always @(posedge clk)
    if(!reset && dut.cpu_access===1'b1 && dut.sync===1'b1 &&
       dut.addr_bus[15:14]===2'b11) rom_fetches=rom_fetches+1;
  always @(posedge hsync)
    if(!reset) hsync_edges=hsync_edges+1;
  integer p,loop_addr,halt_addr;
  task emit(input [7:0] b);
    begin dut.rom.rom[p]=b;p=p+1;end
  endtask
  task lda_imm(input [7:0] b);begin emit(8'ha9);emit(b);end endtask
  task lda_abs(input [15:0] a);begin emit(8'had);emit(a[7:0]);emit(a[15:8]);end endtask
  task sta_abs(input [15:0] a);begin emit(8'h8d);emit(a[7:0]);emit(a[15:8]);end endtask
  task key(input [7:0] b);
    begin @(negedge clk);keycode=8'h80|b;wait(keystrobe===1'b1);
      @(negedge clk);keycode=0;repeat(2) @(negedge clk);end
  endtask
  initial begin
    repeat(10) @(negedge clk);
    reset=0;
    repeat(4*309*3) @(negedge clk);
    if(rom_fetches==0 || hsync_edges<2)
      $fatal(1,"FPGA top idle: ROM fetches=%0d horizontal syncs=%0d",rom_fetches,hsync_edges);
    $display("PASS FPGA top clock/reset, ROM instruction fetches and horizontal sync (%0d fetches, %0d syncs)",rom_fetches,hsync_edges);
    // Test-only fixed ROM program. No hierarchical bus forcing; all
    // MMIO accesses are made by the actual 65C02 in the board top.
    reset=1;repeat(4) @(negedge clk);
    dut.rom.rom[14'h3ffc]=8'h00;dut.rom.rom[14'h3ffd]=8'he0;
    dut.rom.rom[14'h3ffa]=8'h00;dut.rom.rom[14'h3ffb]=8'he1;
    p=14'h2000;
    emit(8'h78);emit(8'ha2);emit(8'hff);emit(8'h9a); // SEI, LDX #$FF, TXS
    lda_imm(8'h5a);sta_abs(16'hbf00);lda_abs(16'hbf00);sta_abs(16'h0200);
    lda_imm(8'h81);sta_abs(16'hbf1c);lda_abs(16'hbf1c);sta_abs(16'h0201);
    lda_imm(8'ha5);sta_abs(16'hbf35);lda_abs(16'hbf35);sta_abs(16'h0202);
    lda_imm(0);sta_abs(16'h0206);
    loop_addr=p;
    lda_abs(16'hbff9);emit(8'h29);emit(8'h01);emit(8'hf0);emit(loop_addr-p-1);
    lda_abs(16'hbff8);sta_abs(16'h0203);
    lda_imm(8'h02);sta_abs(16'hbffa);lda_abs(16'hbff9);sta_abs(16'h0204);
    lda_imm(8'hc7);sta_abs(16'h0205);
    halt_addr=p+16'hc000;emit(8'h4c);emit(halt_addr[7:0]);emit(halt_addr[15:8]);
    p=14'h2100;emit(8'hee);emit(8'h06);emit(8'h02);emit(8'h40); // INC $0206; RTI
    repeat(4) @(negedge clk);reset=0;
    wait(dut.ram.mem[16'h0206]===8'h00 && dut.ram.mem[16'h0202]===8'ha5);
    key(8'h41);
    wait(dut.ram.mem[16'h0205]===8'hc7);
    if(dut.ram.mem[16'h0200]!==8'h5a || dut.ram.mem[16'h0201]!==8'h81 ||
       dut.ram.mem[16'h0203]!==8'h41 || dut.ram.mem[16'h0204]!==8'h00)
      $fatal(1,"FPGA guest MMIO/keyboard readback mismatch");
    key(8'h1c);wait(dut.ram.mem[16'h0206]===8'h01);
    repeat(100) @(negedge clk);restore_n=0;repeat(10) @(negedge clk);restore_n=1;
    wait(dut.ram.mem[16'h0206]===8'h02);
    $display("PASS FPGA actual CPU extended-video decode, keyboard FIFO, keyboard RESTORE and external RESTORE NMI");
    $finish;
  end
  initial begin #2000000;$fatal(1,"FPGA top timeout");end
endmodule
