`ifndef MGK_VIEWPORT_CLIP_H
`define MGK_VIEWPORT_CLIP_H
`include "viewport_edge.v"
// Four screen half-planes, integer XY and interpolated Q8.8 Z.
module mgk_viewport_clip(
 input clk,reset,start,input [4:0] count,input [815:0] vertices,
 output reg busy,done,error,output reg [4:0] out_count,output reg [1007:0] result
);
 reg [1:0] side;
 reg [1:0] state;
 reg [4:0] n;
 reg [1007:0] work;
 wire [1007:0] permuted,restored,clipped;
 wire [4:0] cn;
 wire ed,ee;
 wire [15:0] plane=side==1?16'd255:side==3?16'd239:16'd0;
 genvar k;
 generate for(k=0;k<21;k=k+1)begin: axes
 // Move clipping coordinate into the high word, retain other two.
 assign permuted[k*48+:48]=side[1]?{work[k*48+16+:16],work[k*48+32+:16],work[k*48+:16]}:{work[k*48+:16],work[k*48+32+:16],work[k*48+16+:16]};
 assign restored[k*48+:48]=side[1]?{clipped[k*48+16+:16],clipped[k*48+32+:16],clipped[k*48+:16]}:{clipped[k*48+16+:16],clipped[k*48+:16],clipped[k*48+32+:16]};
 end endgenerate
 mgk_viewport_edge edge_clip(clk,reset,busy&&state==1,n,permuted,plane,side[0],,ed,ee,cn,clipped);
 always @(posedge clk)begin
 if(reset)begin busy<=0;done<=0;error<=0;out_count<=0;result<=1008'b0;side<=0;state<=0;n<=0;work<=1008'b0;end
 else if(!busy&&start)begin
 done<=0;error<=0;
 if(count>17)error<=1;
 else if(count<3)begin done<=1;out_count<=0;result<=1008'b0;end
 else begin busy<=1;side<=0;state<=1;n<=count;work[815:0]<=vertices;work[1007:816]<=192'b0;end
 end else if(busy)case(state)
 1:state<=2;
 2:if(ee)begin busy<=0;error<=1;end else if(ed)begin
 if(cn<3)begin busy<=0;done<=1;out_count<=0;result<=1008'b0;end
 else if(side==3)begin busy<=0;done<=1;out_count<=cn;result<=restored;end
 else begin side<=side+1'b1;n<=cn;work<=restored;state<=1;end
 end
 default:begin busy<=0;error<=1;end
 endcase
 end
endmodule
`endif
