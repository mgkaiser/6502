`ifndef MGK_MATH_ACCEL
`define MGK_MATH_ACCEL
module mgk_math(input clk,reset,cs,we,input [3:0] addr,input [7:0] din,output reg [7:0] dout);
reg [15:0] a,b,angle;
reg [31:0] product;
reg [15:0] sine,cosine;
reg [31:0] dividend,quotient;
reg [16:0] remainder;
reg [15:0] divisor;
reg [5:0] steps;
reg div_error,negate_result,negate_remainder,wide_div;
reg [15:0] rem_out;
wire [31:0] wide_num={angle,a};
wire [16:0] next_rem=take_bit?trial-{1'b0,divisor}:trial;
wire [16:0] trial={remainder[15:0],dividend[31]};
wire take_bit=trial>={1'b0,divisor};
wire [31:0] next_q={quotient[30:0],take_bit};
wire [31:0] numerator={8'b0,a,8'b0};
wire [31:0] signed_num=a[15]?32'd0-{{8{a[15]}},a,8'b0}:numerator;
wire [31:0] ua={16'b0,a},ub={16'b0,b};
wire [31:0] unsigned_product=ua*ub;
wire [31:0] signed_product=unsigned_product-(a[15]?{b,16'b0}:32'b0)-(b[15]?{a,16'b0}:32'b0);
function [15:0] trig;
input [7:0] phase;
reg [6:0] index;
reg [15:0] magnitude;
begin
 index=phase[6]?7'd64-{1'b0,phase[5:0]}:{1'b0,phase[5:0]};
 case(index)
      7'd0: magnitude=16'd0;
      7'd1: magnitude=16'd6;
      7'd2: magnitude=16'd13;
      7'd3: magnitude=16'd19;
      7'd4: magnitude=16'd25;
      7'd5: magnitude=16'd31;
      7'd6: magnitude=16'd38;
      7'd7: magnitude=16'd44;
      7'd8: magnitude=16'd50;
      7'd9: magnitude=16'd56;
      7'd10: magnitude=16'd62;
      7'd11: magnitude=16'd68;
      7'd12: magnitude=16'd74;
      7'd13: magnitude=16'd80;
      7'd14: magnitude=16'd86;
      7'd15: magnitude=16'd92;
      7'd16: magnitude=16'd98;
      7'd17: magnitude=16'd104;
      7'd18: magnitude=16'd109;
      7'd19: magnitude=16'd115;
      7'd20: magnitude=16'd121;
      7'd21: magnitude=16'd126;
      7'd22: magnitude=16'd132;
      7'd23: magnitude=16'd137;
      7'd24: magnitude=16'd142;
      7'd25: magnitude=16'd147;
      7'd26: magnitude=16'd152;
      7'd27: magnitude=16'd157;
      7'd28: magnitude=16'd162;
      7'd29: magnitude=16'd167;
      7'd30: magnitude=16'd172;
      7'd31: magnitude=16'd177;
      7'd32: magnitude=16'd181;
      7'd33: magnitude=16'd185;
      7'd34: magnitude=16'd190;
      7'd35: magnitude=16'd194;
      7'd36: magnitude=16'd198;
      7'd37: magnitude=16'd202;
      7'd38: magnitude=16'd206;
      7'd39: magnitude=16'd209;
      7'd40: magnitude=16'd213;
      7'd41: magnitude=16'd216;
      7'd42: magnitude=16'd220;
      7'd43: magnitude=16'd223;
      7'd44: magnitude=16'd226;
      7'd45: magnitude=16'd229;
      7'd46: magnitude=16'd231;
      7'd47: magnitude=16'd234;
      7'd48: magnitude=16'd237;
      7'd49: magnitude=16'd239;
      7'd50: magnitude=16'd241;
      7'd51: magnitude=16'd243;
      7'd52: magnitude=16'd245;
      7'd53: magnitude=16'd247;
      7'd54: magnitude=16'd248;
      7'd55: magnitude=16'd250;
      7'd56: magnitude=16'd251;
      7'd57: magnitude=16'd252;
      7'd58: magnitude=16'd253;
      7'd59: magnitude=16'd254;
      7'd60: magnitude=16'd255;
      7'd61: magnitude=16'd255;
      7'd62: magnitude=16'd256;
      7'd63: magnitude=16'd256;
      7'd64: magnitude=16'd256;
 default:magnitude=0;
 endcase
 trig=phase[7]?16'd0-magnitude:magnitude;
end
endfunction
always @(posedge clk) begin
 if(reset) begin a<=0;b<=0;angle<=0;product<=0;sine<=0;cosine<=0;steps<=0;div_error<=0;dividend<=0;quotient<=0;remainder<=0;divisor<=0;negate_result<=0;negate_remainder<=0;wide_div<=0;rem_out<=0;end
 else if(steps!=0) begin
 dividend<={dividend[30:0],1'b0};
 remainder<=take_bit?trial-{1'b0,divisor}:trial;
 quotient<=next_q;
 steps<=steps-1'b1;
 if(steps==1) begin
 product<=negate_result?32'd0-next_q:next_q;
 if(wide_div) rem_out<=negate_remainder?16'd0-next_rem[15:0]:next_rem[15:0];
 end
 end else if(cs && we) case(addr)
 0:a[7:0]<=din;1:a[15:8]<=din;2:b[7:0]<=din;3:b[15:8]<=din;
 8:angle[7:0]<=din;9:angle[15:8]<=din;
 14:begin div_error<=0;wide_div<=0;case(din)
 0:product<=unsigned_product;
 1:product<=signed_product;
 2:begin sine<=trig(angle[15:8]);cosine<=trig(angle[15:8]+8'd64);end
 3,4,5,6,7:begin
 if(b==0 || (din==7 && wide_num==32'h80000000 && b==16'hffff)) begin div_error<=1;product<=0;rem_out<=0;end
 else begin
 dividend<=din==7 && angle[15] ? 32'd0-wide_num : din>=6 ? wide_num : din==5 ? 32'd65536 : din==4 ? signed_num : numerator;
 wide_div<=din>=6;
 negate_remainder<=din==7 && angle[15];
 divisor<=(din==4 || din==7) && b[15] ? 16'd0-b : b;
 negate_result<=(din==4 && (a[15]^b[15])) || (din==7 && (angle[15]^b[15]));
 quotient<=0;remainder<=0;steps<=32;
 end end
 endcase end
 endcase
end
always @* begin
 case(addr)
 0:dout=a[7:0];1:dout=a[15:8];2:dout=b[7:0];3:dout=b[15:8];
 4:dout=product[7:0];5:dout=product[15:8];6:dout=product[23:16];7:dout=product[31:24];
 8:dout=angle[7:0];9:dout=angle[15:8];
 10:dout=wide_div ? rem_out[7:0] : sine[7:0];11:dout=wide_div ? rem_out[15:8] : sine[15:8];12:dout=cosine[7:0];13:dout=cosine[15:8];
 14:dout={6'b0,div_error,steps!=0};15:dout=127;default:dout=255;
 endcase
end
endmodule
`endif
