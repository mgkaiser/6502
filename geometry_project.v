`ifndef MGK_GEOMETRY_PROJECT_H
`define MGK_GEOMETRY_PROJECT_H
// Perspective projection of camera-space signed Q8.8 XYZ.
// focal and near_z are positive (focal in integer pixels, near_z in Q8.8); centers are signed integer pixels.
// Output X/Y remain signed integer screen coordinates; Z is preserved.
module mgk_geometry_project(
 input clk,reset,start,
 input [47:0] vertex,
 input [15:0] focal,near_z,
 input [15:0] center_x,center_y,
 output reg busy,done,error,
 output reg [47:0] result
);
 localparam IDLE=0,DIV_X=1,DIV_Y=2;
 reg [1:0] state;
 reg [31:0] dividend,quotient;
 reg [16:0] remainder;
 reg [15:0] divisor;
 reg [5:0] steps;
 reg negative;
 reg [15:0] cx,cy,z_hold,y_hold,focal_hold;
 reg [15:0] x_projected;
 task begin_division;
  input [15:0] coordinate;
  input [15:0] focal_value;
  input [15:0] depth;
  reg [15:0] magnitude;
  begin
   magnitude=coordinate[15] ? (16'd0-coordinate) : coordinate;
   negative<=coordinate[15];
   dividend<= {16'b0,magnitude} * {16'b0,focal_value};
   divisor<=depth;
   quotient<=0;remainder<=0;steps<=32;
  end
 endtask
 always @(posedge clk) begin
  if(reset) begin
   busy<=0;done<=0;error<=0;result<=0;state<=IDLE;
   dividend<=0;quotient<=0;remainder<=0;divisor<=0;steps<=0;negative<=0;
   cx<=0;cy<=0;z_hold<=0;y_hold<=0;focal_hold<=0;x_projected<=0;
  end else if(!busy && start) begin
   done<=0;error<=0;
   if($signed(vertex[47:32])<$signed(near_z) || vertex[47:32]==0 || near_z[15] || focal==0) begin busy<=0;done<=0;error<=1;end
   else begin
    busy<=1;cx<=center_x;cy<=center_y;z_hold<=vertex[47:32];y_hold<=vertex[31:16];focal_hold<=focal;
    state<=DIV_X;begin_division(vertex[15:0],focal,vertex[47:32]);
   end
  end else if(busy && steps!=0) begin : active_division
   reg [16:0] trial;
   reg take_bit;
   reg [16:0] next_remainder;
   reg [31:0] next_quotient;
   reg [31:0] final_quotient;
   reg [15:0] signed_q;
   reg signed [16:0] sum_x;
   reg signed [16:0] sum_y;
   reg quotient_overflow;
   trial={remainder[15:0],dividend[31]};
   take_bit=trial>={1'b0,divisor};
   next_remainder=take_bit?trial-{1'b0,divisor}:trial;
   next_quotient={quotient[30:0],take_bit};
   final_quotient=next_quotient;
   signed_q=negative?(16'd0-final_quotient[15:0]):final_quotient[15:0];
   sum_x=$signed(signed_q)+$signed(cx);
   sum_y=$signed(signed_q)+$signed(cy);
   quotient_overflow=|final_quotient[31:16] || (!negative && final_quotient[15]) || (negative && final_quotient[15:0]>16'h8000);
   dividend<={dividend[30:0],1'b0};
   remainder<=next_remainder;
   quotient<=next_quotient;
   steps<=steps-1'b1;
   if(steps==1) begin
    if(quotient_overflow) begin busy<=0;error<=1;done<=0;end
    else if(state==DIV_X) begin
     if(sum_x>17'sd32767 || sum_x< -17'sd32768) begin busy<=0;error<=1;done<=0;end
     else begin
      x_projected<=sum_x[15:0];state<=DIV_Y;
      begin_division(y_hold,focal_hold,z_hold);
     end
    end else if(state==DIV_Y) begin
     if(sum_y>17'sd32767 || sum_y< -17'sd32768) begin busy<=0;error<=1;done<=0;end
     else begin result<={z_hold,sum_y[15:0],x_projected};busy<=0;done<=1;end
    end
   end
  end
 end
endmodule
`endif
