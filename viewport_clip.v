`ifndef MGK_VIEWPORT_CLIP_H
`define MGK_VIEWPORT_CLIP_H
`include "viewport_edge.v"
module mgk_viewport_clip(
 input clk,reset,start,input [4:0] count,input [815:0] vertices,
 output reg busy,done,error,output reg [4:0] out_count,output reg [1007:0] result
);
 reg [1:0] side,state;
 reg [4:0] n;
 wire [47:0] permuted [0:20];
 wire [47:0] clipped [0:20];
 wire [4:0] cn;
 wire ed,ee;
 wire [15:0] plane=side==1?16'd255:side==3?16'd239:16'd0;
 wire load_input=!busy&&start&&count>=3&&count<=17;
 wire load_edge=busy&&state==2&&ed&&!ee&&cn>=3&&side!=3;
 wire save_edge=busy&&state==2&&ed&&!ee&&cn>=3&&side==3;
 wire clear_result=(!busy&&start&&count<3)||(busy&&state==2&&ed&&!ee&&cn<3);
 reg [1007:0] work;
 wire [1007:0] next_work;
 genvar k;
 generate for(k=0;k<21;k=k+1)begin: axes
 wire [47:0] v=work[k*48+:48];
 assign permuted[k]={side[1]?v[31:16]:v[15:0],v[47:32],side[1]?v[15:0]:v[31:16]};
 assign next_work[k*48+:48]={clipped[k][31:16],side[1]?clipped[k][47:32]:clipped[k][15:0],side[1]?clipped[k][15:0]:clipped[k][47:32]};
 end endgenerate
 always @(posedge clk)begin
 if(reset)begin work<=1008'b0;result<=1008'b0;end
 else begin
 if(load_input)work<={192'b0,vertices};
 else if(load_edge)work<=next_work;
 if(clear_result)result<=1008'b0;
 else if(save_edge)result<=next_work;
 end
 end
`ifdef MGK1_NO_VIEWPORT_EDGE
 assign ed=0; assign ee=1; assign cn=0; generate for(k=0;k<21;k=k+1)begin: disabled_edge
 assign clipped[k]=0;
 end endgenerate
`else
 mgk_viewport_edge edge_clip(clk,reset,busy&&state==1,n,permuted,plane,side[0],,ed,ee,cn,clipped);
`endif
 always @(posedge clk)begin
 if(reset)begin busy<=0;done<=0;error<=0;out_count<=0;side<=0;state<=0;n<=0;end
 else if(!busy&&start)begin
 done<=0;error<=0;
 if(count>17)error<=1;
 else if(count<3)begin done<=1;out_count<=0;end
 else begin busy<=1;side<=0;state<=1;n<=count;end
 end else if(busy)case(state)
 1:state<=2;
 2:if(ee)begin busy<=0;error<=1;end else if(ed)begin
 if(cn<3)begin busy<=0;done<=1;out_count<=0;end
 else if(side==3)begin busy<=0;done<=1;out_count<=cn;end
 else begin side<=side+1'b1;n<=cn;state<=1;end
 end
 default:begin busy<=0;error<=1;end
 endcase
 end
endmodule
`endif
