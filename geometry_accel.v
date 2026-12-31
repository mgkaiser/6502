`ifndef MGK_GEOMETRY_ACCEL_H
`define MGK_GEOMETRY_ACCEL_H
// One vertex per request. Column-major signed Q8.8 matrix.
// One multiply-accumulate per clock; output valid until next start.
module mgk_geometry_accel(
 input clk,reset,start,
 input [143:0] matrix,
 input [47:0] vertex,translation,
 output reg busy,done,error,
 output reg [47:0] result
);
 reg [143:0] m;
 reg [47:0] v,t;
 reg [1:0] row,col;
 reg signed [39:0] acc;
 reg [47:0] pending;
 always @(posedge clk) begin
  if(reset) begin busy<=0;done<=0;error<=0;result<=0;row<=0;col<=0;acc<=0;pending<=0;m<=0;v<=0;t<=0;end
  else if(!busy && start) begin
   m<=matrix;v<=vertex;t<=translation;row<=0;col<=0;acc<=0;
   busy<=1;done<=0;error<=0;pending<=0;
  end else if(busy) begin : active_mac
   reg [3:0] idx;
   reg signed [15:0] a;
   reg signed [15:0] b;
   reg signed [31:0] product;
   reg signed [39:0] total;
   reg signed [15:0] offset;
   reg signed [39:0] scaled;
   reg signed [39:0] shifted;
   idx={2'b0,row}+({2'b0,col}*4'd3);
   a=m[idx*16+:16];
   b=v[col*16+:16];
   product=a*b;
   total=acc+{{8{product[31]}},product};
   offset=t[row*16+:16];
   scaled={{8{total[39]}},total[39:8]};
   shifted=scaled+{{24{offset[15]}},offset};
   if(col!=2) begin acc<=total;col<=col+1'b1;end
   else if(shifted>40'sd32767 || shifted< -40'sd32768) begin busy<=0;error<=1;done<=0;end
   else begin
    pending[row*16+:16]<=shifted[15:0];
    if(row==2) begin result<={shifted[15:0],pending[31:0]};busy<=0;done<=1;end
    else begin row<=row+1'b1;col<=0;acc<=0;end
   end
  end
 end
endmodule
`endif
