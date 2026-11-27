`ifndef ROM_H
`define ROM_H

/*
 * ROM_sync - 32 KB synchronous, read-only memory.
 *
 * A - number of address bits (default = 15, giving 32 KB)
 * D - number of data bits (default = 8)
 * LOAD_FILE - set to 1 to initialize the ROM from "rom.hex"
 *
 * The default image is filled with 65C02 NOP ($EA), and the reset,
 * NMI, and IRQ/BRK vectors all point to $8000. This gives the CPU a
 * harmless default program when no external ROM image is supplied.
 */
module ROM_sync(clk, addr, dout);

  parameter A = 15;
  parameter D = 8;
  parameter LOAD_FILE = 0;

  input clk;
  input [A-1:0] addr;
  output reg [D-1:0] dout;

  reg [D-1:0] mem [0:(1<<A)-1];
  integer i;

  initial begin
    // Default to NOP instructions throughout the ROM.
    for (i = 0; i < (1<<A); i = i + 1)
      mem[i] = 8'hEA;

    // CPU vectors are at the top of the 32 KB ROM window:
    // $FFFA/$FFFB = NMI, $FFFC/$FFFD = RESET,
    // $FFFE/$FFFF = IRQ/BRK.
    mem[15'h7FFA] = 8'h00;
    mem[15'h7FFB] = 8'h80;
    mem[15'h7FFC] = 8'h00;
    mem[15'h7FFD] = 8'h80;
    mem[15'h7FFE] = 8'h00;
    mem[15'h7FFF] = 8'h80;

    // Use a literal filename: Eightbit Studio's WASM Verilog
    // frontend mishandles a parameterized string passed to $readmemh.
    if (LOAD_FILE)
      $readmemh("rom.hex", mem);
  end

  // Synchronous read, matching RAM_sync and the CPU's split-phase bus.
  always @(posedge clk)
    dout <= mem[addr];

endmodule

`endif
