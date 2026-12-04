`ifndef MGK_CPU_SPEED
`define MGK_CPU_SPEED
// Fractional cycle enable. The enable is stable from rising to falling
// edge; CPU bus transactions and RDY use the same enable.
module mgk_cpu_speed #(parameter SYSTEM_HZ=19429920)(
 input clk,reset,write_speed,input [7:0] din,
 output reg [7:0] speed,output tick);
 reg [25:0] phase;
 reg [25:0] increment;
 always @* begin
  case (speed)
   8'd1: increment = 26'd1000000;
   8'd2: increment = 26'd2000000;
   8'd4: increment = 26'd4000000;
   default: increment = 26'd8000000;
  endcase
 end
 localparam [25:0] RATE=SYSTEM_HZ;
 wire [25:0] sum=phase+increment;
 assign tick=sum>=RATE;
 // Update after the CPU consumes the enable, not at the bus write edge.
 reg [7:0] requested;
 always @(posedge clk)
  if(reset) requested<=8;
  else if(write_speed && (din==1 || din==2 || din==4 || din==8))
   requested<=din;
 always @(negedge clk)
  if(reset) begin phase<=0;speed<=8;end
  else if(requested!=speed) begin phase<=0;speed<=requested;end
  else if(tick) phase<=sum-RATE;
  else phase<=sum;
endmodule
`endif
