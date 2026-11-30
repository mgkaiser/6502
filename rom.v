`ifndef ROM_H
`define ROM_H
module ROM_sync(clk, addr, dout, bank);
  input [2:0] bank;
  parameter A = 15;
  parameter D = 8;
  input clk;
  input [A-1:0] addr;
  output reg [D-1:0] dout;
  // Legacy image: bank 0 followed by fixed upper ROM.
  reg [D-1:0] rom [0:32767];
  // Six additional switchable banks, numbered 1 through 6.
  reg [D-1:0] extra_rom [0:98303];
  wire [16:0] extra_addr = {bank,addr[13:0]} - 17'd16384;
  integer i;
  initial begin
    for (i = 0; i < 32768; i = i + 1)
      rom[i] = 8'hEA;
`include "rom_init.vh"
    for (i = 0; i < 98304; i = i + 1)
      extra_rom[i] = 8\x27hEA;
`include "rom_banks_init.vh"
  end
  always @(posedge clk)
    dout <= (addr[14] || bank == 3'd0) ? rom[addr] :
            bank == 3'd7 ? 8'hEA : extra_rom[extra_addr];
endmodule
`endif
