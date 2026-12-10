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
 if(reset)begin busy<=0;done<=0;error<=0;out_count<=0;result[0+:48]<=48'b0;result[48+:48]<=48'b0;result[96+:48]<=48'b0;result[144+:48]<=48'b0;result[192+:48]<=48'b0;result[240+:48]<=48'b0;result[288+:48]<=48'b0;result[336+:48]<=48'b0;result[384+:48]<=48'b0;result[432+:48]<=48'b0;result[480+:48]<=48'b0;result[528+:48]<=48'b0;result[576+:48]<=48'b0;result[624+:48]<=48'b0;result[672+:48]<=48'b0;result[720+:48]<=48'b0;result[768+:48]<=48'b0;result[816+:48]<=48'b0;result[864+:48]<=48'b0;result[912+:48]<=48'b0;result[960+:48]<=48'b0;side<=0;state<=0;n<=0;work[0+:48]<=48'b0;work[48+:48]<=48'b0;work[96+:48]<=48'b0;work[144+:48]<=48'b0;work[192+:48]<=48'b0;work[240+:48]<=48'b0;work[288+:48]<=48'b0;work[336+:48]<=48'b0;work[384+:48]<=48'b0;work[432+:48]<=48'b0;work[480+:48]<=48'b0;work[528+:48]<=48'b0;work[576+:48]<=48'b0;work[624+:48]<=48'b0;work[672+:48]<=48'b0;work[720+:48]<=48'b0;work[768+:48]<=48'b0;work[816+:48]<=48'b0;work[864+:48]<=48'b0;work[912+:48]<=48'b0;work[960+:48]<=48'b0;end
 else if(!busy&&start)begin
 done<=0;error<=0;
 if(count>17)error<=1;
 else if(count<3)begin done<=1;out_count<=0;result[0+:48]<=48'b0;result[48+:48]<=48'b0;result[96+:48]<=48'b0;result[144+:48]<=48'b0;result[192+:48]<=48'b0;result[240+:48]<=48'b0;result[288+:48]<=48'b0;result[336+:48]<=48'b0;result[384+:48]<=48'b0;result[432+:48]<=48'b0;result[480+:48]<=48'b0;result[528+:48]<=48'b0;result[576+:48]<=48'b0;result[624+:48]<=48'b0;result[672+:48]<=48'b0;result[720+:48]<=48'b0;result[768+:48]<=48'b0;result[816+:48]<=48'b0;result[864+:48]<=48'b0;result[912+:48]<=48'b0;result[960+:48]<=48'b0;end
 else begin busy<=1;side<=0;state<=1;n<=count;work[0+:48]<=vertices[0+:48];work[48+:48]<=vertices[48+:48];work[96+:48]<=vertices[96+:48];work[144+:48]<=vertices[144+:48];work[192+:48]<=vertices[192+:48];work[240+:48]<=vertices[240+:48];work[288+:48]<=vertices[288+:48];work[336+:48]<=vertices[336+:48];work[384+:48]<=vertices[384+:48];work[432+:48]<=vertices[432+:48];work[480+:48]<=vertices[480+:48];work[528+:48]<=vertices[528+:48];work[576+:48]<=vertices[576+:48];work[624+:48]<=vertices[624+:48];work[672+:48]<=vertices[672+:48];work[720+:48]<=vertices[720+:48];work[768+:48]<=vertices[768+:48];work[816+:48]<=48'b0;work[864+:48]<=48'b0;work[912+:48]<=48'b0;work[960+:48]<=48'b0;end
 end else if(busy)case(state)
 1:state<=2;
 2:if(ee)begin busy<=0;error<=1;end else if(ed)begin
 if(cn<3)begin busy<=0;done<=1;out_count<=0;result[0+:48]<=48'b0;result[48+:48]<=48'b0;result[96+:48]<=48'b0;result[144+:48]<=48'b0;result[192+:48]<=48'b0;result[240+:48]<=48'b0;result[288+:48]<=48'b0;result[336+:48]<=48'b0;result[384+:48]<=48'b0;result[432+:48]<=48'b0;result[480+:48]<=48'b0;result[528+:48]<=48'b0;result[576+:48]<=48'b0;result[624+:48]<=48'b0;result[672+:48]<=48'b0;result[720+:48]<=48'b0;result[768+:48]<=48'b0;result[816+:48]<=48'b0;result[864+:48]<=48'b0;result[912+:48]<=48'b0;result[960+:48]<=48'b0;end
 else if(side==3)begin busy<=0;done<=1;out_count<=cn;result[0+:48]<=restored[0+:48];result[48+:48]<=restored[48+:48];result[96+:48]<=restored[96+:48];result[144+:48]<=restored[144+:48];result[192+:48]<=restored[192+:48];result[240+:48]<=restored[240+:48];result[288+:48]<=restored[288+:48];result[336+:48]<=restored[336+:48];result[384+:48]<=restored[384+:48];result[432+:48]<=restored[432+:48];result[480+:48]<=restored[480+:48];result[528+:48]<=restored[528+:48];result[576+:48]<=restored[576+:48];result[624+:48]<=restored[624+:48];result[672+:48]<=restored[672+:48];result[720+:48]<=restored[720+:48];result[768+:48]<=restored[768+:48];result[816+:48]<=restored[816+:48];result[864+:48]<=restored[864+:48];result[912+:48]<=restored[912+:48];result[960+:48]<=restored[960+:48];end
 else begin side<=side+1'b1;n<=cn;work[0+:48]<=restored[0+:48];work[48+:48]<=restored[48+:48];work[96+:48]<=restored[96+:48];work[144+:48]<=restored[144+:48];work[192+:48]<=restored[192+:48];work[240+:48]<=restored[240+:48];work[288+:48]<=restored[288+:48];work[336+:48]<=restored[336+:48];work[384+:48]<=restored[384+:48];work[432+:48]<=restored[432+:48];work[480+:48]<=restored[480+:48];work[528+:48]<=restored[528+:48];work[576+:48]<=restored[576+:48];work[624+:48]<=restored[624+:48];work[672+:48]<=restored[672+:48];work[720+:48]<=restored[720+:48];work[768+:48]<=restored[768+:48];work[816+:48]<=restored[816+:48];work[864+:48]<=restored[864+:48];work[912+:48]<=restored[912+:48];work[960+:48]<=restored[960+:48];state<=1;end
 end
 default:begin busy<=0;error<=1;end
 endcase
 end
endmodule
`endif
