`ifndef MGK_BUS_ARBITER_H
`define MGK_BUS_ARBITER_H
// CPU advances on falling phi2; memory commits on rising phi2.
// Change ownership only after the CPU completes its current cycle.
module mgk_bus_arbiter(input clk,reset,request,output reg grant,output ready);
 always @(negedge clk or posedge reset)
   if(reset) grant<=0; else grant<=request;
 assign ready=!grant;
endmodule
`endif
