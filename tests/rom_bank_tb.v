`timescale 1ns/1ps
`include "rom.v"
module rom_bank_tb;
reg clk=0;
reg [14:0] addr=0;
reg [2:0] bank=0;
wire [7:0] q;
ROM_sync dut(.clk(clk),.addr(addr),.dout(q),.bank(bank));
always #5 clk=~clk;
task check(input [14:0] a,input [2:0] b,input [7:0] expected);
begin @(negedge clk);addr=a;bank=b;@(posedge clk);#1;if(q!==expected)$fatal(1,"bank %d addr %h got %h expected %h",b,a,q,expected);end
endtask
initial begin
#1;dut.rom[0]=8'h11;dut.rom[16384]=8'h22;dut.extra_rom[0]=8'h33;dut.extra_rom[98303]=8'h44;
check(0,0,8'h11);check(0,1,8'h33);check(15'h3fff,6,8'h44);check(0,7,8'hea);check(15'h4000,0,8'h22);check(15'h4000,6,8'h22);check(15'h4000,7,8'h22);$display("PASS ROM banking");$finish;
end
endmodule
