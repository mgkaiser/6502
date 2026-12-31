`ifndef MGK_VIEWPORT_EDGE_H
`define MGK_VIEWPORT_EDGE_H
// Convex camera-space polygon, 3..21 input vertices, up to 21 output.
// Packed signed Q8.8 XYZ; retain z >= near_z. Iterative unsigned division.
module mgk_viewport_edge(
 input clk,reset,start,input [4:0] count,input [47:0] vertices [0:20],input [15:0] near_z,input keep_less,
 output reg busy,done,error,output reg [4:0] out_count,output reg [47:0] result [0:20]
);
 localparam EDGE=0,DIV_X=1,DIV_Y=2,EMIT=3;
 reg [1:0] state;
 reg [47:0] saved [0:20];
 reg [4:0] n,index,used;
 reg [15:0] plane,ix;
 reg [47:0] a,b;
 reg [47:0] work [0:20];
 integer j;
 reg [31:0] dividend,q;
 reg [16:0] rem;
 reg [15:0] den;
 reg [5:0] steps;
 reg neg,less;
 wire [47:0] next_vertex=saved[index];
 wire ain=less?($signed(a[47:32]) <= $signed(plane)):($signed(a[47:32]) >= $signed(plane));
 wire bin=less?($signed(next_vertex[47:32]) <= $signed(plane)):($signed(next_vertex[47:32]) >= $signed(plane));
 wire [47:0] lo=($signed(a[47:32])<$signed(next_vertex[47:32]))?a:next_vertex;
 wire [47:0] hi=($signed(a[47:32])<$signed(next_vertex[47:32]))?next_vertex:a;
 wire [15:0] distance=plane-lo[47:32];
 wire [15:0] span=hi[47:32]-lo[47:32];
 task divide_axis;
 input [15:0] low_coord,high_coord,num,divisor;
 reg signed [16:0] diff;
 reg [15:0] mag;
 begin
 diff=$signed({high_coord[15],high_coord})-$signed({low_coord[15],low_coord});
 mag=diff[16]?-diff:diff;
 neg<=diff[16];dividend<={16'b0,mag}*{16'b0,num};
 den<=divisor;q<=0;rem<=0;steps<=32;
 end endtask
 task advance;
 begin
 a<=next_vertex;
 if(index==n-1)begin
  busy<=0;done<=1;
 end else begin index<=index+1'b1;state<=EDGE;end
 end endtask
 always @(posedge clk) begin
 if(reset)begin busy<=0;done<=0;error<=0;out_count<=0;for(j=0;j<21;j=j+1)result[j]<=0;state<=EDGE;for(j=0;j<21;j=j+1)saved[j]<=0;n<=0;index<=0;used<=0;plane<=0;ix<=0;a<=0;b<=0;for(j=0;j<21;j=j+1)work[j]<=0;dividend<=0;q<=0;rem<=0;den<=0;steps<=0;neg<=0;less<=0;end
 else if(!busy && start)begin
 done<=0;error<=0;
 if(count<3||count>21)error<=1;
 else begin busy<=1;for(j=0;j<21;j=j+1)saved[j]<=vertices[j];n<=count;index<=0;used<=0;plane<=near_z;less<=keep_less;a<=vertices[count-1];for(j=0;j<21;j=j+1)work[j]<=0;state<=EDGE;end
 end else if(busy)case(state)
 EDGE:begin
 // Endpoints exactly on plane are emitted only once.
 if(ain!=bin && a[47:32]!=plane && next_vertex[47:32]!=plane)begin
 b<=next_vertex;divide_axis(lo[15:0],hi[15:0],distance,span);state<=DIV_X;
 end else if(bin)begin
 if(used==21)begin busy<=0;error<=1;end
 else begin
 work[used]<=next_vertex;used<=used+1'b1;
 if(index==n-1)begin for(j=0;j<21;j=j+1)result[j]<=work[j];result[used]<=next_vertex;out_count<=used+1'b1;end
 advance;
 end
 end else begin
 if(index==n-1)begin for(j=0;j<21;j=j+1)result[j]<=work[j];out_count<=used;end
 advance;
 end
 end
 DIV_X,DIV_Y:begin : active_division
 reg [16:0] trial;
 reg take;
 reg [31:0] nq;
 reg [15:0] delta;
 reg [47:0] low_hold;
 reg [47:0] high_hold;
 reg [15:0] sx;
 reg [15:0] sy;
 trial={rem[15:0],dividend[31]};
 take=trial>={1'b0,den};
 nq={q[30:0],take};
 delta=neg?(16'b0-nq[15:0]):nq[15:0];
 low_hold=($signed(a[47:32])<$signed(b[47:32]))?a:b;
 high_hold=($signed(a[47:32])<$signed(b[47:32]))?b:a;
 sx=low_hold[15:0]+delta;
 sy=low_hold[31:16]+delta;
 dividend<={dividend[30:0],1'b0};q<=nq;rem<=take?trial-{1'b0,den}:trial;steps<=steps-1'b1;
 if(steps==1)begin
 if(state==DIV_X)begin ix<=sx[15:0];divide_axis(low_hold[31:16],high_hold[31:16],plane-low_hold[47:32],high_hold[47:32]-low_hold[47:32]);state<=DIV_Y;end
 else if(used==21)begin busy<=0;error<=1;end
 else begin work[used]<={plane,sy[15:0],ix};used<=used+1'b1;state<=EMIT;end
 end
 end
 EMIT:begin
 if(bin && used==21)begin busy<=0;error<=1;end
 else begin
 if(bin)begin work[used]<=b;used<=used+1'b1;end
 if(index==n-1)begin for(j=0;j<21;j=j+1)result[j]<=work[j];if(bin)result[used]<=b;out_count<=used+{4'b0,bin};end
 advance;
 end
 end
 endcase
 end
endmodule
`endif
