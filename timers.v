`ifndef MGK_TIMERS
`define MGK_TIMERS
module mgk_timers(input clk,reset,cs,we,input [3:0] addr,input [7:0] din,output reg [7:0] dout,output reg [3:0] events);
reg [15:0] reload[0:3], count[0:3];
reg [1:0] control[0:3];
wire [1:0] n=addr[3:2];
integer i;
always @* begin
case(addr[1:0])
0:dout=reload[n][7:0];
1:dout=reload[n][15:8];
2:dout={6'b0,control[n]};
3:dout=count[n][15:8];
endcase
end
always @(posedge clk) begin
events<=0;
for(i=0;i<4;i=i+1) begin
if(reset) begin reload[i]<=0;count[i]<=0;control[i]<=0;end
else begin
if(control[i][0]) begin
if(count[i]==0) begin events[i]<=1;count[i]<=reload[i];if(!control[i][1]) control[i][0]<=0;end
else count[i]<=count[i]-1;
end
if(cs && we && n==i) case(addr[1:0])
0:reload[i][7:0]<=din;
1:reload[i][15:8]<=din;
2:begin control[i]<=din[1:0];count[i]<=reload[i];end
3:count[i]<=reload[i];
endcase
end
end
end
endmodule
`endif
