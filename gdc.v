`ifndef MGK_GDC_H
`define MGK_GDC_H
// Asynchronous inclusive Bresenham line, 256x240 indexed bitmap.
module mgk_gdc(input clk,reset,cs,we,input [3:0] reg_addr,input [7:0] din,
 output reg [7:0] dout,output request,input grant,output [17:0] addr,output [7:0] data,output reg event_irq);
 reg [7:0] cfg[0:7];
 reg busy,done,error,irq_enable,active_irq;
 reg [7:0] x,y,tx,ty,color;
 reg [17:0] base;
 reg [7:0] dx,dy,major;
 reg [8:0] ax,ay;
 wire [7:0] cfg_dx = cfg[2]>=cfg[0] ? cfg[2]-cfg[0] : cfg[0]-cfg[2];
 wire [7:0] cfg_dy = cfg[3]>=cfg[1] ? cfg[3]-cfg[1] : cfg[1]-cfg[3];
 wire [7:0] cfg_major = cfg_dx>=cfg_dy ? cfg_dx : cfg_dy;
 wire [8:0] sum_x = ax+{1'b0,dx};
 wire [8:0] sum_y = ay+{1'b0,dy};
 wire [8:0] threshold = {1'b0,major};
 wire step_x = sum_x>=threshold;
 wire step_y = sum_y>=threshold;
 wire visible = y<8'd240;
 wire [18:0] last_addr = {1'b0,cfg[7][1:0],cfg[6],cfg[5]}+19'd61439;
 assign request=busy && visible;
 assign addr=base+{2'b0,y,x};
 assign data=color;
 integer i;
 always @* begin
   dout=8'hff;
   if(reg_addr==4'd15) dout={7'b0,irq_enable};
   else if(reg_addr==4'd6) dout={5'b0,error,done,busy};
   else if(reg_addr>=4'd7 && reg_addr<=4'd14) dout=cfg[reg_addr-4'd7];
 end
 always @(posedge clk) begin
   if(reset) begin
     busy<=0;done<=0;error<=0;irq_enable<=0;active_irq<=0;event_irq<=0;
     for(i=0;i<8;i=i+1) cfg[i]<=0;
   end else begin
     event_irq<=0;
     if(cs && we && reg_addr==4'd15) irq_enable<=din[0];
     if(cs && we && reg_addr>=4'd7 && reg_addr<=4'd14) cfg[reg_addr-4'd7]<=din;
     if(cs && we && reg_addr==4'd6) begin
       if(din[1]) done<=0;
       if(din[2]) error<=0;
       if(din[0]) begin
         if(busy || cfg[7]>8'd3 || last_addr>=19'h3f900) error<=1;
         else begin
           busy<=1;done<=0;error<=0;active_irq<=irq_enable;
           x<=cfg[0];y<=cfg[1];tx<=cfg[2];ty<=cfg[3];color<=cfg[4];
           base<={cfg[7][1:0],cfg[6],cfg[5]};
           dx<=cfg_dx;dy<=cfg_dy;major<=cfg_major;
           ax<={2'b0,cfg_major[7:1]};ay<={2'b0,cfg_major[7:1]};
         end
       end
     end
     if(busy && (!visible || grant)) begin
       if(x==tx && y==ty) begin busy<=0;done<=1;event_irq<=active_irq;end
       else begin
         if(step_x) x<=x<tx ? x+1'b1 : x-1'b1;
         if(step_y) y<=y<ty ? y+1'b1 : y-1'b1;
         ax<=step_x ? sum_x-threshold : sum_x;
         ay<=step_y ? sum_y-threshold : sum_y;
       end
     end
   end
 end
endmodule
`endif
