`ifndef ROM_H
`define ROM_H
module ROM_sync(clk, addr, dout, bank);
parameter A=14, D=8;
input clk;
input [A-1:0] addr;
input [3:0] bank;
output reg [D-1:0] dout;
reg [D-1:0] rom [0:16383];
reg [D-1:0] extra_rom [0:114687];
wire [16:0] extra_addr={bank,addr[12:0]}-17'd8192;
integer i;
initial begin
 for(i=0;i<16384;i=i+1) rom[i]=8'hEA;
 for(i=0;i<114688;i=i+1) extra_rom[i]=8'hEA;
`include "rom_init.vh"
`include "rom_banks_init.vh"
end
always @(posedge clk)
 dout <= addr[13] || bank==0 ? rom[addr] : bank==15 ? 8'hEA : extra_rom[extra_addr];
endmodule
`endif
