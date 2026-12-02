`ifndef MGK_GDC_H
`define MGK_GDC_H
// Asynchronous inclusive Bresenham line, 256x240 indexed bitmap.
module mgk_gdc(input clk,reset,cs,we,input [3:0] reg_addr,input [7:0] din,
 output reg [7:0] dout,output request,input grant,output [17:0] addr,output [7:0] data,output reg event_irq,output list_request,output [23:0] list_addr,input [7:0] list_data,input list_valid,list_error);
 reg [7:0] cfg[0:7];
 reg busy,done,error,irq_enable,active_irq;
 reg [2:0] op,state;
 reg [7:0] left_x,right_x,top_y,bottom_y;
 reg [23:0] pc;
 reg [15:0] remaining;
 reg [3:0] field;
 reg list_mode;
 reg [7:0] args[0:7];
 localparam DRAW=3'd0,FETCH=3'd1,SETUP=3'd2;
 assign list_request=busy && state==FETCH;
 assign list_addr=pc;
 wire [7:0] cmd_x1=list_mode?args[0]:cfg[0];
 wire [7:0] cmd_y1=list_mode?args[1]:cfg[1];
 wire [7:0] cmd_x2=list_mode?args[2]:cfg[2];
 wire [7:0] cmd_y2=list_mode?args[3]:cfg[3];
 wire [7:0] cmd_color=list_mode?args[4]:cfg[4];
 wire [7:0] cmd_hi=list_mode?args[7]:cfg[7];
 wire [17:0] cmd_base={cmd_hi[1:0],list_mode?args[6]:cfg[6],list_mode?args[5]:cfg[5]};
 reg [7:0] x,y,tx,ty,color;
 reg [17:0] base;
 reg [7:0] dx,dy,major;
 reg [8:0] ax,ay;
 wire [7:0] cfg_dx = cmd_x2>=cmd_x1 ? cmd_x2-cmd_x1 : cmd_x1-cmd_x2;
 wire [7:0] cfg_dy = cmd_y2>=cmd_y1 ? cmd_y2-cmd_y1 : cmd_y1-cmd_y2;
 wire [7:0] cfg_major = cfg_dx>=cfg_dy ? cfg_dx : cfg_dy;
 wire [8:0] sum_x = ax+{1'b0,dx};
 wire [8:0] sum_y = ay+{1'b0,dy};
 wire [8:0] threshold = {1'b0,major};
 wire step_x = sum_x>=threshold;
 wire step_y = sum_y>=threshold;
 wire visible = y<8'd240;
 wire [18:0] last_addr = {1'b0,cmd_base}+19'd61439;
 wire edge_pixel=x==left_x || x==right_x || y==top_y || y==bottom_y;
 wire draw_pixel=visible && (op!=3'd1 || edge_pixel);
 assign request=busy && state==DRAW && draw_pixel;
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
     busy<=0;done<=0;error<=0;irq_enable<=0;active_irq<=0;event_irq<=0;state<=DRAW;list_mode<=0;op<=0;pc<=0;remaining<=0;field<=0;
     for(i=0;i<8;i=i+1) cfg[i]<=0;
   end else begin
     event_irq<=0;
     if(cs && we && reg_addr==4'd15) irq_enable<=din[0];
     if(cs && we && reg_addr>=4'd7 && reg_addr<=4'd14) cfg[reg_addr-4'd7]<=din;
     if(cs && we && reg_addr==4'd6) begin
       if(din[1]) done<=0;
       if(din[2]) error<=0;
       if(din[0]) begin
         if(busy) error<=1;
         else begin
           busy<=1;done<=0;error<=0;active_irq<=irq_enable;
           list_mode<=din[5:3]==3'd3;
           op<=din[5:3];
           if(din[5:3]==3'd3) begin
             pc<={cfg[2],cfg[1],cfg[0]};
             remaining<={cfg[4],cfg[3]};
             field<=0;state<=FETCH;
           end else state<=SETUP;
         end
       end
     end
     if(busy && state==FETCH) begin
       if(remaining==0 || list_error) begin busy<=0;error<=1;event_irq<=active_irq;end
       else if(list_valid) begin
         pc<=pc+24'd1;remaining<=remaining-16'd1;
         if(field==0) begin
           if(list_data==8'hff) begin busy<=0;done<=1;event_irq<=active_irq;end
           else if(list_data>8'd2) begin busy<=0;error<=1;event_irq<=active_irq;end
           else begin op<=list_data[2:0];field<=1;end
         end else begin
           args[field-4'd1]<=list_data;
           if(field==4'd8) begin field<=0;state<=SETUP;end
           else field<=field+4'd1;
         end
       end
     end
     if(busy && state==SETUP) begin
       if(op>3'd2 || cmd_hi>8'd3 || last_addr>=19'h3f900) begin
         busy<=0;error<=1;event_irq<=active_irq;
       end else begin
         color<=cmd_color;base<=cmd_base;
         tx<=cmd_x2;ty<=cmd_y2;
         left_x<=cmd_x1<=cmd_x2?cmd_x1:cmd_x2;
         right_x<=cmd_x1<=cmd_x2?cmd_x2:cmd_x1;
         top_y<=cmd_y1<=cmd_y2?cmd_y1:cmd_y2;
         bottom_y<=cmd_y1<=cmd_y2?cmd_y2:cmd_y1;
         x<=op==0?cmd_x1:(cmd_x1<=cmd_x2?cmd_x1:cmd_x2);
         y<=op==0?cmd_y1:(cmd_y1<=cmd_y2?cmd_y1:cmd_y2);
         dx<=cfg_dx;dy<=cfg_dy;major<=cfg_major;
         ax<={2'b0,cfg_major[7:1]};ay<={2'b0,cfg_major[7:1]};
         state<=DRAW;
       end
     end
     if(busy && state==DRAW && (!draw_pixel || grant)) begin
       if((op==0 && x==tx && y==ty) || (op!=0 && x==right_x && y==bottom_y)) begin
         if(list_mode) state<=FETCH;
         else begin busy<=0;done<=1;event_irq<=active_irq;end
       end else if(op==0) begin
         if(step_x) x<=x<tx ? x+1'b1 : x-1'b1;
         if(step_y) y<=y<ty ? y+1'b1 : y-1'b1;
         ax<=step_x ? sum_x-threshold : sum_x;
         ay<=step_y ? sum_y-threshold : sum_y;
       end else if(x==right_x) begin x<=left_x;y<=y+1'b1;end
       else x<=x+1'b1;
     end
   end
 end
endmodule
`endif
