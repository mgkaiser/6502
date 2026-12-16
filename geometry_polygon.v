`ifndef MGK_GEOMETRY_POLYGON_H
`define MGK_GEOMETRY_POLYGON_H
`include "geometry_accel.v"
`include "geometry_clip.v"
`include "geometry_project.v"
// Transform, clip, then project one convex polygon. Atomic output.
module mgk_geometry_polygon(
 input clk,reset,start,input [4:0] count,input [767:0] vertices,
 input [143:0] matrix,input [47:0] translation,
 input [15:0] focal,near_z,center_x,center_y,input cull_enable,
 output reg busy,done,error,output reg [4:0] out_count,output reg [815:0] result
);
 localparam MAC=0,MAC_WAIT=1,CLIP=2,CLIP_WAIT=3,PROJ=4,PROJ_WAIT=5,CULL=6;
 reg [2:0] state;
 reg cull;
 reg signed [39:0] area;
 wire [4:0] next_i=(i==cn-1)?5'd0:i+5'd1;
 wire signed [15:0] ax=work[i][15:0],ay=work[i][31:16];
 wire signed [15:0] bx=work[next_i][15:0],by=work[next_i][31:16];
 wire signed [31:0] cross_a=ax*by,cross_b=ay*bx;
 wire signed [39:0] area_next=area+{{8{cross_a[31]}},cross_a}-{{8{cross_b[31]}},cross_b};
 reg [4:0] n,i;
 reg [767:0] source;
 reg [47:0] camera [0:15];
 reg [47:0] work [0:16];
 wire [767:0] camera_packed;
 wire [815:0] work_packed;
 genvar g;
 generate for(g=0;g<16;g=g+1) begin: pack_camera
 assign camera_packed[g*48+:48]=camera[g];
 end
 for(g=0;g<17;g=g+1) begin: pack_work
 assign work_packed[g*48+:48]=work[g];
 end endgenerate
 integer k;
 reg [143:0] m;
 reg [47:0] t;
 reg [15:0] f,z,cx,cy;
 wire md,me,cd,ce,pd,pe;
 wire [47:0] mv,pv;
 wire [815:0] cv;
 wire [4:0] cn;
 mgk_geometry_accel mac(clk,reset,busy&&state==MAC,m,source[i*48+:48],t,,md,me,mv);
 mgk_geometry_clip clip(clk,reset,busy&&state==CLIP,n,camera_packed,z,,cd,ce,cn,cv);
 mgk_geometry_project project(clk,reset,busy&&state==PROJ,cv[i*48+:48],f,z,cx,cy,,pd,pe,pv);
 always @(posedge clk)begin
 if(reset)begin busy<=0;done<=0;error<=0;out_count<=0;result<=0;state<=MAC;cull<=0;area<=0;n<=0;i<=0;source<=0;for(k=0;k<16;k=k+1) camera[k]<=0;for(k=0;k<17;k=k+1) work[k]<=0;m<=0;t<=0;f<=0;z<=0;cx<=0;cy<=0;end
 else if(!busy&&start)begin
 done<=0;error<=0;
 if(count<3||count>16||focal==0||near_z==0||near_z[15])error<=1;
 else begin busy<=1;state<=MAC;cull<=cull_enable;area<=0;n<=count;i<=0;source<=vertices;for(k=0;k<16;k=k+1) camera[k]<=0;for(k=0;k<17;k=k+1) work[k]<=0;m<=matrix;t<=translation;f<=focal;z<=near_z;cx<=center_x;cy<=center_y;end
 end else if(busy)case(state)
 MAC:state<=MAC_WAIT;
 MAC_WAIT:if(me)begin busy<=0;error<=1;end else if(md)begin
 camera[i]<=mv;
 if(i==n-1)begin i<=0;state<=CLIP;end else begin i<=i+1'b1;state<=MAC;end
 end
 CLIP:state<=CLIP_WAIT;
 CLIP_WAIT:if(ce)begin busy<=0;error<=1;end else if(cd)begin
 if(cn<3)begin result<=0;out_count<=0;busy<=0;done<=1;end
 else begin i<=0;state<=PROJ;end
 end
 PROJ:state<=PROJ_WAIT;
 PROJ_WAIT:if(pe)begin busy<=0;error<=1;end else if(pd)begin
 work[i]<=pv;
 if(i==cn-1)begin
 if(cull)begin i<=0;area<=0;state<=CULL;end
 else begin result<=work_packed;result[i*48+:48]<=pv;out_count<=cn;busy<=0;done<=1;end
 end
 else begin i<=i+1'b1;state<=PROJ;end
 end
 CULL:begin
 area<=area_next;
 if(i==cn-1)begin
  if(area_next<0)begin result<=work_packed;out_count<=cn;end
  else begin result<=0;out_count<=0;end
  busy<=0;done<=1;
 end else i<=i+1'b1;
 end
 default:begin busy<=0;error<=1;end
 endcase
 end
endmodule
`endif
