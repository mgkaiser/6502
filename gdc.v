`ifndef MGK_GDC_H
`define MGK_GDC_H
`include "affine_blitter.v"
// Asynchronous inclusive Bresenham line, 256x240 indexed bitmap.
module mgk_gdc(input clk,reset,cs,we,input [3:0] reg_addr,input [7:0] din,
 output reg [7:0] dout,output request,input grant,output [17:0] addr,output [7:0] data,output vram_we,input [7:0] vram_din,output reg event_irq,output list_request,output [23:0] list_addr,input [7:0] list_data,input list_valid,list_error,input auto_start,input [23:0] auto_addr,input [15:0] auto_length,output auto_ready,output auto_done,output auto_error);
`ifdef MGK1_NO_GDC_POLYGON
 localparam POLYGON_ENABLED=0;
`else
 localparam POLYGON_ENABLED=1;
`endif
 reg [7:0] cfg[0:7];
 reg busy,done,error,irq_enable,active_irq;
 reg auto_owned;
 assign auto_ready=!busy;
 assign auto_done=auto_owned&&!busy&&done;
 assign auto_error=auto_owned&&!busy&&error;
 reg [2:0] op;
 reg [3:0] state;
 reg [7:0] left_x,right_x,top_y,bottom_y;
 reg [23:0] pc;
 reg [15:0] remaining;
 reg [3:0] field;
 reg list_mode;
 reg [7:0] args[0:7];
 localparam DRAW=4'd0,FETCH=4'd1,SETUP=4'd2,POLYFETCH=4'd3,POLYTEST=4'd4,POLYEDGE=4'd5,SCAN=4'd6,DIVIDE=4'd7,AFFETCH=4'd8,AFSTART=4'd9,AFRUN=4'd10;
 reg [5:0] affine_index;
 reg [511:0] affine_payload;
 reg affine_triangle;
 wire affine_request,affine_we,affine_done,affine_error;
 wire [17:0] affine_addr;
 wire [7:0] affine_data;
 mgk_affine_blitter affine(.clk(clk),.reset(reset),.start(busy && state==AFSTART),
   .payload(affine_payload),.triangle(affine_triangle),.grant(grant && busy && state==AFRUN),.read_data(vram_din),
   .request(affine_request),.write(affine_we),.addr(affine_addr),.data(affine_data),
   .done(affine_done),.error(affine_error));
 reg [7:0] vx[0:15],vy[0:15];
 reg [4:0] vertices,vi,ei;
 reg [255:0] crossings;
 reg [7:0] scan_min,scan_max,scan_left,scan_right;
 reg [7:0] edge_x[0:15];
 reg [8:0] edge_rem[0:15];
 reg [8:0] accum;
 reg [7:0] next_x;
 reg parity;
 assign list_request=busy && (state==FETCH || state==POLYFETCH || state==AFFETCH);
 assign list_addr=pc;
 reg [7:0] x,y,tx,ty,color;
 reg [17:0] base;
 reg [7:0] dx,dy,major;
 reg [8:0] ax,ay;
 wire visible = y<8'd240;
 wire edge_pixel=x==left_x || x==right_x || y==top_y || y==bottom_y;
 wire draw_pixel=visible && ((POLYGON_ENABLED && state==SCAN) ? (parity ^ crossings[x]) : (op!=3'd1 || edge_pixel));
 assign request=busy && ((state==AFRUN)?affine_request:((state==DRAW || state==SCAN) && draw_pixel));
 assign addr=state==AFRUN?affine_addr:base+{2'b0,y,x};
 assign data=state==AFRUN?affine_data:color;
 assign vram_we=state==AFRUN?affine_we:1'b1;
 integer i;
 always @* begin
   dout=8'hff;
   if(reg_addr==4'd15) dout={7'b0,irq_enable};
   else if(reg_addr==4'd6) dout={5'b0,error,done,busy};
   else if(reg_addr>=4'd7 && reg_addr<=4'd14) dout=cfg[reg_addr-4'd7];
 end
 always @(posedge clk) begin
   if(reset) begin
     auto_owned<=0;busy<=0;done<=0;error<=0;irq_enable<=0;active_irq<=0;event_irq<=0;state<=DRAW;list_mode<=0;op<=0;pc<=0;remaining<=0;field<=0;
     for(i=0;i<8;i=i+1) cfg[i]<=0;
   end else begin
     event_irq<=0;
     if(auto_owned&&!busy)auto_owned<=0;
     if(cs && we && reg_addr==4'd15) irq_enable<=din[0];
     if(cs && we && reg_addr>=4'd7 && reg_addr<=4'd14) cfg[reg_addr-4'd7]<=din;
     if(auto_start && auto_ready)begin
       auto_owned<=1;busy<=1;done<=0;error<=0;active_irq<=irq_enable;list_mode<=1;op<=3;pc<=auto_addr;remaining<=auto_length;field<=0;state<=FETCH;
     end else if(cs && we && reg_addr==4'd6 && !auto_owned) begin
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
           else if(list_data>8'd8 || list_data==8'd3) begin busy<=0;error<=1;event_irq<=active_irq;end
           else if(list_data==8'd7 || list_data==8'd8) begin op<=3'd7;affine_triangle<=list_data==8'd8;affine_index<=0;state<=AFFETCH;end
           else begin op<=list_data[2:0];field<=1;end
         end else begin
           args[field-4'd1]<=list_data;
           if(field==4'd8) begin field<=0;state<=SETUP;end
           else field<=field+4'd1;
         end
       end
     end
     if(busy && state==AFFETCH) begin
       if(remaining==0 || list_error) begin busy<=0;error<=1;event_irq<=active_irq;end
       else if(list_valid) begin
         pc<=pc+24'd1;remaining<=remaining-16'd1;
         affine_payload[{affine_index,3'b000}+:8]<=list_data;
         if(affine_index==(affine_triangle?6'd63:6'd51)) state<=AFSTART;
         else affine_index<=affine_index+6'd1;
       end
     end
     if(busy && state==AFSTART) state<=AFRUN;
     if(busy && state==AFRUN && affine_done) begin
       if(affine_error) begin busy<=0;error<=1;event_irq<=active_irq;end
       else state<=FETCH;
     end
     if(busy && state==SETUP) begin : active_setup
       reg [7:0] cmd_x1;
       reg [7:0] cmd_y1;
       reg [7:0] cmd_x2;
       reg [7:0] cmd_y2;
       reg [7:0] cmd_color;
       reg [7:0] cmd_hi;
       reg [17:0] cmd_base;
       reg [7:0] cfg_dx;
       reg [7:0] cfg_dy;
       reg [7:0] cfg_major;
       reg [18:0] last_addr;
       cmd_x1=list_mode?args[0]:cfg[0];
       cmd_y1=list_mode?args[1]:cfg[1];
       cmd_x2=list_mode?args[2]:cfg[2];
       cmd_y2=list_mode?args[3]:cfg[3];
       cmd_color=list_mode?args[4]:cfg[4];
       cmd_hi=list_mode?args[7]:cfg[7];
       cmd_base={cmd_hi[1:0],list_mode?args[6]:cfg[6],list_mode?args[5]:cfg[5]};
       cfg_dx=cmd_x2>=cmd_x1 ? cmd_x2-cmd_x1 : cmd_x1-cmd_x2;
       cfg_dy=cmd_y2>=cmd_y1 ? cmd_y2-cmd_y1 : cmd_y1-cmd_y2;
       cfg_major=cfg_dx>=cfg_dy ? cfg_dx : cfg_dy;
       last_addr={1'b0,cmd_base}+19'd61439;
       if((op==3'd3 || op>3'd6 || (!POLYGON_ENABLED && (op==3'd4 || op==3'd5))) || cmd_hi>8'd3 || last_addr>=19'h3f900) begin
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
         if(op==3'd6) begin x<=0;y<=0;left_x<=0;right_x<=255;top_y<=0;bottom_y<=239;state<=DRAW;end
         else if(POLYGON_ENABLED && (op==3'd4 || op==3'd5)) begin
           if(!list_mode || args[0]<8'd3 || args[0]>8'd16) begin busy<=0;error<=1;event_irq<=active_irq;end
           else begin vertices<=args[0][4:0];vi<=0;field<=0;scan_min<=8'd255;scan_max<=0;scan_left<=8'd255;scan_right<=0;state<=POLYFETCH;end
         end else state<=DRAW;
       end
     end
     if(POLYGON_ENABLED && busy && state==POLYFETCH) begin
       if(remaining==0 || list_error) begin busy<=0;error<=1;event_irq<=active_irq;end
       else if(list_valid) begin
         pc<=pc+24'd1;remaining<=remaining-16'd1;
         if(field==0) begin
           vx[vi[3:0]]<=list_data;field<=1;
           if(list_data<scan_left) scan_left<=list_data;
           if(list_data>scan_right) scan_right<=list_data;
         end
         else begin
           vy[vi[3:0]]<=list_data;field<=0;
           if(list_data<scan_min) scan_min<=list_data;
           if(list_data>scan_max) scan_max<=list_data;
           if(vi+5'd1==vertices) begin
             ei<=0;state<=POLYEDGE;
           end else vi<=vi+5'd1;
         end
       end
     end
     if(POLYGON_ENABLED && busy && state==POLYEDGE) begin : active_polyedge
       reg [3:0] e0;
       reg [3:0] e1;
       reg [7:0] lx;
       reg [7:0] edge_dx;
       reg [7:0] edge_dy;
       reg [7:0] edge_major;
       e0=ei[3:0];
       e1=(ei+5'd1==vertices)?4'd0:ei[3:0]+4'd1;
       lx=vy[e0]<=vy[e1]?vx[e0]:vx[e1];
       edge_dx=vx[e0]>=vx[e1]?vx[e0]-vx[e1]:vx[e1]-vx[e0];
       edge_dy=vy[e0]>=vy[e1]?vy[e0]-vy[e1]:vy[e1]-vy[e0];
       edge_major=edge_dx>=edge_dy?edge_dx:edge_dy;
       if(op==3'd5) begin
         edge_x[e0]<=lx;edge_rem[e0]<=0;
         if(ei+5'd1==vertices) begin
           if(scan_min>=8'd240 || scan_min==scan_max) state<=FETCH;
           else begin y<=scan_min;ei<=0;crossings<=256'b0;state<=POLYTEST;end
         end else ei<=ei+5'd1;
       end else begin
       x<=vx[e0];y<=vy[e0];tx<=vx[e1];ty<=vy[e1];
       dx<=edge_dx;dy<=edge_dy;major<=edge_major;
       ax<={2'b0,edge_major[7:1]};ay<={2'b0,edge_major[7:1]};
       state<=DRAW;
       end
     end
     if(POLYGON_ENABLED && busy && state==POLYTEST) begin : active_polytest
       reg [3:0] e0;
       reg [3:0] e1;
       reg [7:0] lx;
       reg [7:0] ly;
       reg [7:0] hx;
       reg [7:0] hy;
       reg [7:0] distance;
       reg [7:0] intersection;
       e0=ei[3:0];
       e1=(ei+5'd1==vertices)?4'd0:ei[3:0]+4'd1;
       lx=vy[e0]<=vy[e1]?vx[e0]:vx[e1];
       ly=vy[e0]<=vy[e1]?vy[e0]:vy[e1];
       hx=vy[e0]<=vy[e1]?vx[e1]:vx[e0];
       hy=vy[e0]<=vy[e1]?vy[e1]:vy[e0];
       distance=hx>=lx?hx-lx:lx-hx;
       intersection=edge_x[e0]+((hx>=lx && edge_rem[e0]!=0)?8'd1:8'd0);
       if(y>=ly && y<hy) begin
         crossings[intersection]<=~crossings[intersection];
         accum<=edge_rem[e0]+{1'b0,distance};next_x<=edge_x[e0];state<=DIVIDE;
       end
       else if(ei+5'd1==vertices) begin x<=scan_left;parity<=0;state<=SCAN;end
       else ei<=ei+5'd1;
     end
     if(POLYGON_ENABLED && busy && state==DIVIDE) begin : active_divide
       reg [3:0] e0;
       reg [3:0] e1;
       reg [7:0] lx;
       reg [7:0] ly;
       reg [7:0] hx;
       reg [7:0] hy;
       reg [7:0] span;
       e0=ei[3:0];
       e1=(ei+5'd1==vertices)?4'd0:ei[3:0]+4'd1;
       lx=vy[e0]<=vy[e1]?vx[e0]:vx[e1];
       ly=vy[e0]<=vy[e1]?vy[e0]:vy[e1];
       hx=vy[e0]<=vy[e1]?vx[e1]:vx[e0];
       hy=vy[e0]<=vy[e1]?vy[e1]:vy[e0];
       span=hy-ly;
       if(accum>={1'b0,span}) begin accum<=accum-{1'b0,span};next_x<=hx>=lx?next_x+8'd1:next_x-8'd1;end
       else begin
         edge_x[e0]<=next_x;edge_rem[e0]<=accum;
         if(ei+5'd1==vertices) begin x<=scan_left;parity<=0;state<=SCAN;end
         else begin ei<=ei+5'd1;state<=POLYTEST;end
       end
     end
     if(POLYGON_ENABLED && busy && state==SCAN && (!draw_pixel || grant)) begin
       parity<=parity^crossings[x];
       if(x==scan_right) begin
         if(y+8'd1==scan_max || y==8'd239) state<=FETCH;
         else begin y<=y+1'b1;ei<=0;crossings<=256'b0;state<=POLYTEST;end
       end else x<=x+1'b1;
     end
     if(busy && state==DRAW && (!draw_pixel || grant)) begin : active_draw
       reg [8:0] sum_x;
       reg [8:0] sum_y;
       reg [8:0] threshold;
       reg step_x;
       reg step_y;
       sum_x=ax+{1'b0,dx};
       sum_y=ay+{1'b0,dy};
       threshold={1'b0,major};
       step_x=sum_x>=threshold;
       step_y=sum_y>=threshold;
       if(op==3'd4 || op==3'd5) begin
         if(x==tx && y==ty) begin
           if(ei+5'd1==vertices) begin
             if(op==3'd4 || scan_min>=8'd240) state<=FETCH;
             else begin y<=scan_min;ei<=0;crossings<=256'b0;state<=POLYTEST;end
           end else begin ei<=ei+5'd1;state<=POLYEDGE;end
         end else begin
           if(step_x) x<=x<tx ? x+1'b1 : x-1'b1;
           if(step_y) y<=y<ty ? y+1'b1 : y-1'b1;
           ax<=step_x ? sum_x-threshold : sum_x;
           ay<=step_y ? sum_y-threshold : sum_y;
         end
       end else if((op==0 && x==tx && y==ty) || (op!=0 && x==right_x && y==bottom_y)) begin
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
