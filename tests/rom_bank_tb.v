`timescale 1ns/1ps
`include "rom.v"
module rom_bank_tb;
reg clk=0;
reg [13:0] addr=0;
reg [3:0] bank=0;
wire [7:0] q;
ROM_sync dut(.clk(clk),.addr(addr),.dout(q),.bank(bank));
always #5 clk=~clk;
task check(input [13:0] a,input [3:0] b,input [7:0] expected);
begin @(negedge clk);addr=a;bank=b;@(posedge clk);#1;if(q!==expected)$fatal(1,"bank %d addr %h got %h expected %h",b,a,q,expected);end
endtask
integer i;
initial begin
#1;dut.rom[0]=8'h11;dut.rom[8192]=8'h22;dut.extra_rom[0]=8'h33;dut.extra_rom[114687]=8'h44;
for(i=1;i<15;i=i+1) dut.extra_rom[(i-1)*8192]=i;
for(i=1;i<15;i=i+1) begin check(0,i,i);check(14'h2000,i,8'h22);end
dut.extra_rom[0]=8'h33;
check(0,0,8'h11);check(0,1,8'h33);check(14'h1fff,14,8'h44);check(0,15,8'hea);check(14'h2000,0,8'h22);check(14'h2000,6,8'h22);check(14'h2000,15,8'h22);$display("PASS ROM banking");$finish;
end
endmodule
