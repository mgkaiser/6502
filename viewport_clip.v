`ifndef MGK_VIEWPORT_CLIP_H
`define MGK_VIEWPORT_CLIP_H
`include "viewport_edge.v"
module mgk_viewport_clip(
 input clk,reset,start,input [4:0] count,input [815:0] vertices,
 output reg busy,done,error,output reg [4:0] out_count,output wire [1007:0] result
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
 genvar k;
 generate for(k=0;k<21;k=k+1)begin: axes
 reg [15:0] x,y,z,rx,ry,rz;
 wire [15:0] ix,iy,iz;
 if(k<17)begin: source
 assign ix=vertices[k*48+:16];
 assign iy=vertices[k*48+16+:16];
 assign iz=vertices[k*48+32+:16];
 end else begin: padding
 assign ix=16'b0;assign iy=16'b0;assign iz=16'b0;
 end
 wire [15:0] cx=side[1]?clipped[k][15:0]:clipped[k][47:32];
 wire [15:0] cy=side[1]?clipped[k][47:32]:clipped[k][15:0];
 wire [15:0] cz=clipped[k][31:16];
 assign permuted[k][15:0]=side[1]?x:y;
 assign permuted[k][31:16]=z;
 assign permuted[k][47:32]=side[1]?y:x;
 assign result[k*48+:16]=rx;
 assign result[k*48+16+:16]=ry;
 assign result[k*48+32+:16]=rz;
 always @(posedge clk)begin
 if(reset)begin x<=0;y<=0;z<=0;rx<=0;ry<=0;rz<=0;end
 else begin
 if(load_input)begin x<=ix;y<=iy;z<=iz;end
 else if(load_edge)begin x<=cx;y<=cy;z<=cz;end
 if(clear_result)begin rx<=0;ry<=0;rz<=0;end
 else if(save_edge)begin rx<=cx;ry<=cy;rz<=cz;end
 end
 end
 end endgenerate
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
