`ifndef MGK_IRQ_CONTROLLER
`define MGK_IRQ_CONTROLLER
module irq_controller(input clk,reset,cs,we,input [3:0] addr,input [7:0] din,input [31:0] sources,output reg [7:0] dout,output irq);
reg [31:0] pending,enable;
reg global_enable;
reg [31:0] clear_mask;
wire [31:0] active=pending & enable;
assign irq=global_enable && |active;
integer i;
always @* begin
 clear_mask=0;
 if(cs && we && addr>=8 && addr<=11) clear_mask[(addr-8)*8 +: 8]=din;
 dout=8'hff;
 case(addr)
 0,1,2,3: dout=pending[addr*8 +: 8];
 4,5,6,7: dout=enable[(addr-4)*8 +: 8];
 12: begin
  dout=8'hff;
  for(i=31;i>=0;i=i-1) if(active[i]) dout=i;
 end
 13: dout={7'b0,global_enable};
 default: dout=8'hff;
 endcase
end
always @(posedge clk) begin
 if(reset) begin pending<=0;enable<=0;global_enable<=0;end
 else begin
  pending<=(pending & ~clear_mask)|sources;
  if(cs && we && addr>=4 && addr<=7) enable[(addr-4)*8 +: 8]<=din;
  if(cs && we && addr==13) global_enable<=din[0];
 end
end
endmodule
`endif
