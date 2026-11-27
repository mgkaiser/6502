`ifndef ROM_H
`define ROM_H

// 32 KB synchronous ROM initialized by the 8bitworkshop assembler.
module ROM_sync(clk, addr, dout);
  parameter A = 15;
  parameter D = 8;
  input clk;
  input [A-1:0] addr;
  output reg [D-1:0] dout;

  reg [D-1:0] rom [0:(1<<A)-1];

  always @(posedge clk)
    dout <= rom[addr];
endmodule

`endif
