`ifndef MGK_AFFINE_SCANOUT_H
`define MGK_AFFINE_SCANOUT_H
// Common texture address mapper. Q16.16 values are extended to 48 bits
// before stepping; signed upper bits are mathematical floor.
module mgk_texture_address(
 input signed [47:0] u,v,input [23:0] texture_base,
 input [15:0] width,height,stride,input [7:0] flags,
 output valid,output [17:0] address
);
 function automatic [10:0] map_axis;
   input signed [31:0] coord;
   input [15:0] limit;
   input [1:0] amode;
   begin
     if(coord>=0 && coord<$signed({16'b0,limit}))
       map_axis={1'b1,coord[9:0]};
     else if(amode==2'd1)
       map_axis={1'b1,(coord<0?10'd0:limit[9:0]-10'd1)};
     else if(amode==2'd2)
       map_axis={1'b1,coord[9:0]&(limit[9:0]-10'd1)};
     else map_axis=0;
   end
 endfunction
 wire [10:0] mu=map_axis($signed(u[47:16]),width,flags[2:1]);
 wire [10:0] mv=map_axis($signed(v[47:16]),height,flags[4:3]);
 wire [25:0] row_offset={16'b0,mv[9:0]}*{10'b0,stride};
 assign valid=mu[10]&&mv[10];
 assign address=texture_base[17:0]+row_offset[17:0]+{8'b0,mu[9:0]};
endmodule

// $BF4A-$BF59: shadow descriptor publication at VBLANK. 15-byte
// descriptor: flags,key,fallback,base24,w16,h16,stride16,table24.
// 240*16 bytes of row parameters are in general VRAM, not an extra RAM.
module mgk_affine_scan_config(
 input clk,reset,cs,we,input [7:0] reg_addr,din,input vblank,
 input miss_toggle,output reg [7:0] dout,
 output reg active,output reg [119:0] active_cfg
);
 reg [119:0] shadow;
 reg pending,disable_pending,error,missed;
 (* ASYNC_REG="TRUE" *) reg miss1,miss2;
 reg miss_seen;
 wire [7:0] flags=shadow[0+:8];
 wire [23:0] tex=shadow[24+:24],table_base=shadow[96+:24];
 wire [15:0] sw=shadow[48+:16],sh=shadow[64+:16],ss=shadow[80+:16];
 wire [31:0] span=({16'b0,sh}-32'd1)*{16'b0,ss};
 wire [39:0] tex_end={16'b0,tex}+{8'b0,span}+{24'b0,sw}-40'd1;
 wire [24:0] table_end={1'b0,table_base}+25'd3839;
 wire invalid=flags[7:5]!=0 || flags[2:1]==3 || flags[4:3]==3 ||
   sw==0 || sw>1024 || sh==0 || sh>1024 || ss<sw ||
   (flags[2:1]==2 && (sw&(sw-16'd1))!=0) ||
   (flags[4:3]==2 && (sh&(sh-16'd1))!=0) ||
   tex_end>=40'h3f900 || table_end>=25'h3f900;
 always @* begin
   dout=8'hff;
   if(reg_addr==8'h4a)dout={4'b0,missed,error,pending,active};
   else if(reg_addr>=8'h4b&&reg_addr<=8'h59)
     dout=shadow[(reg_addr-8'h4b)*8+:8];
 end
 always @(posedge clk) begin
   if(reset)begin shadow<=0;active_cfg<=0;active<=0;pending<=0;disable_pending<=0;error<=0;missed<=0;miss1<=0;miss2<=0;miss_seen<=0;end
   else begin
     miss1<=miss_toggle;miss2<=miss1;miss_seen<=miss2;
     if(cs&&we&&reg_addr==8'h4a)begin
       if(din[2])error<=0;
       if(din[3])missed<=0;
       if(din[7:4]!=0||din[1:0]==3)error<=1;
       else if(din[1:0]!=0)begin
         if(pending || (din[0]&&invalid))error<=1;
         else begin pending<=1;disable_pending<=din[1];end
       end
     end else if(cs&&we&&reg_addr>=8'h4b&&reg_addr<=8'h59)begin
       if(pending)error<=1;
       else shadow[(reg_addr-8'h4b)*8+:8]<=din;
     end
     if(miss2!=miss_seen)missed<=1;
     if(vblank&&pending)begin
       pending<=0;
       if(disable_pending)active<=0;
       else begin active<=1;active_cfg<=shadow;end
     end
   end
 end
endmodule
`endif
