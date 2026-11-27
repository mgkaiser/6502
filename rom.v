`ifndef ROM_H
`define ROM_H
module ROM_sync(clk, addr, dout);
  parameter A = 15;
  parameter D = 8;
  input clk;
  input [A-1:0] addr;
  output reg [D-1:0] dout;
  reg [D-1:0] rom [0:(1<<A)-1];
  integer i;
  initial begin
    for (i = 0; i < (1<<A); i = i + 1)
      rom[i] = 8'hEA;
`include "rom_init.vh"
  end
  always @(posedge clk)
    dout <= rom[addr];
endmodule
`endif
