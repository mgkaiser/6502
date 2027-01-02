`ifndef MGK_AFFINE_BLITTER_H
`define MGK_AFFINE_BLITTER_H
`include "affine_scanout.v"
// GDC list $07: inverse-mapped, nearest-neighbor indexed VRAM blit.
// An accepted synchronous read is captured on the following clock even
// when a higher-priority client owns the port then. Writes wait for grant.
module mgk_affine_blitter(
 input clk,reset,start,input [511:0] payload,input triangle,
 input grant,input [7:0] read_data,
 output request,write,output [17:0] addr,output [7:0] data,
 output reg done,error
);
 wire [7:0] flags=payload[0+:8],key=payload[8+:8];
 wire [23:0] sb=payload[16+:24],db=payload[88+:24];
 wire [15:0] sw=payload[40+:16],sh=payload[56+:16],ss=payload[72+:16];
 wire [15:0] ds=payload[112+:16],dw=payload[128+:16],dh=payload[144+:16];
 wire signed [17:0] rx={{2{payload[175]}},payload[160+:16]};
 wire signed [17:0] ry={{2{payload[191]}},payload[176+:16]};
 wire [15:0] rw=payload[192+:16],rh=payload[208+:16];
 wire signed [47:0] u0={{16{payload[255]}},payload[224+:32]};
 wire signed [47:0] v0={{16{payload[287]}},payload[256+:32]};
 wire signed [47:0] dux={{16{payload[319]}},payload[288+:32]};
 wire signed [47:0] dvx={{16{payload[351]}},payload[320+:32]};
 wire signed [47:0] duy={{16{payload[383]}},payload[352+:32]};
 wire signed [47:0] dvy={{16{payload[415]}},payload[384+:32]};
 // Wide validation, before any texture access or destination write.
 wire [31:0] src_span=({16'b0,sh}-32'd1)*{16'b0,ss},
             dst_span=({16'b0,dh}-32'd1)*{16'b0,ds};
 wire [39:0] src_end={16'b0,sb}+{8'b0,src_span}+{24'b0,sw}-40'd1;
 wire [39:0] dst_end={16'b0,db}+{8'b0,dst_span}+{24'b0,dw}-40'd1;
 wire invalid=flags[7:5]!=3'd0 || flags[2:1]==2'd3 || flags[4:3]==2'd3 ||
   sw==16'd0 || sw>16'd1024 || sh==16'd0 || sh>16'd1024 || ss<sw ||
   dw==16'd0 || dw>16'd256 || dh==16'd0 || dh>16'd240 || ds<dw ||
   rw==16'd0 || rw>16'd1024 || rh==16'd0 || rh>16'd1024 ||
   (flags[2:1]==2'd2 && (sw&(sw-16'd1))!=16'd0) ||
   (flags[4:3]==2'd2 && (sh&(sh-16'd1))!=16'd0) ||
   src_end>=40'h3f900 || dst_end>=40'h3f900 ||
   ({16'b0,sb}<=dst_end && {16'b0,db}<=src_end);
 wire signed [17:0] xe=rx+$signed({2'b0,rw}),ye=ry+$signed({2'b0,rh});
 wire signed [17:0] cl=rx<0?18'sd0:rx,ct=ry<0?18'sd0:ry;
 wire signed [17:0] cr=xe>$signed({2'b0,dw})?$signed({2'b0,dw}):xe;
 wire signed [17:0] cb=ye>$signed({2'b0,dh})?$signed({2'b0,dh}):ye;
 wire [17:0] sx=cl-rx,sy=ct-ry;
 wire [24:0] first_row={16'b0,ct[8:0]}*{9'b0,ds};
 localparam IDLE=3'd0,ALIGN=3'd1,SAMPLE=3'd2,CAPTURE=3'd3,STORE=3'd4;
 reg [2:0] state;
 reg [10:0] skip_x,skip_y;
 reg [8:0] x,y,left,right,bottom;
 reg [17:0] dest_row,dest_addr;
 reg signed [47:0] row_u,row_v,u,v;
 reg [7:0] texel;
 // $08 appends three signed i16 screen vertices. The guest
 // supplies inverse Q16.16 gradients; edge functions mask the rectangle.
 // Normalize winding and step exact signed edge values by addition.
 wire signed [17:0] tx[0:2],ty[0:2];
 genvar k;
 generate for(k=0;k<3;k=k+1) begin: unpack_vertex
   assign tx[k]={{2{payload[431+32*k]}},payload[416+32*k+:16]};
   assign ty[k]={{2{payload[447+32*k]}},payload[432+32*k+:16]};
 end endgenerate
 function automatic signed [36:0] edge_cross;
   input signed [17:0] ax,ay,bx,by;
   reg signed [35:0] m,n;
   begin m=ax*by;n=ay*bx;edge_cross={m[35],m}-{n[35],n};end
 endfunction
 wire signed [36:0] area=edge_cross(tx[1]-tx[0],ty[1]-ty[0],tx[2]-tx[0],ty[2]-ty[0]);
 wire signed [36:0] start_edge[0:2],step_x[0:2],step_y[0:2];
 wire [2:0] top_left,edge_inside;
 reg signed [36:0] edge_value[0:2],edge_row[0:2];
 generate for(k=0;k<3;k=k+1) begin: triangle_edge
   localparam J=(k+1)%3;
   wire signed [17:0] dx=area<0?tx[k]-tx[J]:tx[J]-tx[k];
   wire signed [17:0] dy=area<0?ty[k]-ty[J]:ty[J]-ty[k];
   wire signed [36:0] initial_edge=edge_cross(tx[J]-tx[k],ty[J]-ty[k],cl-tx[k],ct-ty[k]);
   assign start_edge[k]=area<0?-initial_edge:initial_edge;
   assign step_x[k]=-$signed({{19{dy[17]}},dy});
   assign step_y[k]=$signed({{19{dx[17]}},dx});
   assign top_left[k]=(dy<0)||(dy==0&&dx>0);
   assign edge_inside[k]=edge_value[k]>0||(edge_value[k]==0&&top_left[k]);
 end endgenerate
 wire covered=!triangle||(&edge_inside);
 wire sample_valid;
 wire [17:0] source_addr;
 mgk_texture_address mapper(.u(u),.v(v),.texture_base(sb),.width(sw),.height(sh),
   .stride(ss),.flags(flags),.valid(sample_valid),.address(source_addr));
 assign request=(state==SAMPLE && sample_valid && covered) || state==STORE;
 assign write=state==STORE;
 assign addr=write?dest_addr:source_addr;
 assign data=texel;
 task automatic next_pixel;
   integer j;
   begin
     if(x+9'd1==right) begin
       if(y+9'd1==bottom) begin state<=IDLE;done<=1;end
       else begin
         x<=left;y<=y+9'd1;
         row_u<=row_u+duy;row_v<=row_v+dvy;u<=row_u+duy;v<=row_v+dvy;
         if(triangle)for(j=0;j<3;j=j+1)begin edge_row[j]<=edge_row[j]+step_y[j];edge_value[j]<=edge_row[j]+step_y[j];end
         dest_row<=dest_row+{2'b0,ds};dest_addr<=dest_row+{2'b0,ds};
         state<=SAMPLE;
       end
     end else begin
       x<=x+9'd1;u<=u+dux;v<=v+dvx;dest_addr<=dest_addr+18'd1;
       if(triangle)for(j=0;j<3;j=j+1)edge_value[j]<=edge_value[j]+step_x[j];
       state<=SAMPLE;
     end
   end
 endtask
 integer j;
 always @(posedge clk) begin
   if(reset) begin state<=IDLE;done<=0;error<=0;end
   else begin
     done<=0;error<=0;
     case(state)
       IDLE: if(start) begin
         if(invalid || (triangle && area==0)) begin done<=1;error<=1;end
         else if(cl>=cr || ct>=cb) done<=1;
         else begin
           left<=cl[8:0];x<=cl[8:0];y<=ct[8:0];right<=cr[8:0];bottom<=cb[8:0];
           skip_x<=sx[10:0];skip_y<=sy[10:0];row_u<=u0;row_v<=v0;
           dest_row<=db[17:0]+first_row[17:0]+{9'b0,cl[8:0]};
           dest_addr<=db[17:0]+first_row[17:0]+{9'b0,cl[8:0]};
           if(triangle)for(j=0;j<3;j=j+1)begin edge_value[j]<=start_edge[j];edge_row[j]<=start_edge[j];end
           state<=ALIGN;
         end
       end
       ALIGN: begin
         if(skip_x!=11'd0) begin skip_x<=skip_x-11'd1;row_u<=row_u+dux;row_v<=row_v+dvx;end
         else if(skip_y!=11'd0) begin skip_y<=skip_y-11'd1;row_u<=row_u+duy;row_v<=row_v+dvy;end
         else begin u<=row_u;v<=row_v;state<=SAMPLE;end
       end
       SAMPLE: if(!sample_valid || !covered) next_pixel();
               else if(grant) state<=CAPTURE;
       CAPTURE: if(flags[0] && read_data==key) next_pixel();
                else begin texel<=read_data;state<=STORE;end
       STORE: if(grant) next_pixel();
       default: state<=IDLE;
     endcase
   end
 end
endmodule
`endif
