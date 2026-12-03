// FPGA backend. clk and fast_clk must be phase-related, fast_clk >= 16*pixel rate (system clk / PIXEL_DIV).
// CPU port and scheduled renderer port are independent synchronous ports.
module VRAM_fpga(input clk, fast_clk, reset, input [1:0] display_mode,input [17:0] bitmap_base,
 input [7:0] pixel_x,pixel_y, input [8:0] raster_x,raster_y,
 output [23:0] rgb, input [17:0] cpu_addr, input [7:0] cpu_din,
 output reg [7:0] cpu_dout, input cpu_we,cpu_re);
 localparam SPR=18'h3f900, PAL=18'h3fd00;
 (* ram_style="block" *) reg [7:0] general [0:260351];
 // Byte lanes permit CPU byte writes and a whole descriptor fetch.
 reg [127:0] descriptors [0:63];
 reg [23:0] palette [0:255];
 reg [7:0] sprite_flags [0:63];
 integer r;
 wire [9:0] cpu_desc=cpu_addr-SPR;
 wire [9:0] cpu_pal=cpu_addr-PAL;
 wire [7:0] cpu_pi=cpu_pal/3;
 wire [1:0] cpu_pc=cpu_pal%3;
 always @(posedge clk) begin
   if(reset) begin
     for(r=0;r<64;r=r+1) sprite_flags[r]<=0;
   end
   else if(cpu_we) begin
     if(cpu_addr<SPR) general[cpu_addr]<=cpu_din;
     else if(cpu_addr<PAL) begin
       descriptors[cpu_desc[9:4]][cpu_desc[3:0]*8 +: 8]<=cpu_din;
       if(cpu_desc[3:0]==5) sprite_flags[cpu_desc[9:4]]<=cpu_din;
     end else palette[cpu_pi][(2-cpu_pc)*8 +: 8]<=cpu_din;
   end
   if(cpu_re) begin
     if(cpu_addr<SPR) cpu_dout<=general[cpu_addr];
     else if(cpu_addr<PAL) begin
       if(cpu_desc[3:0]==5) cpu_dout<=sprite_flags[cpu_desc[9:4]];
       else cpu_dout<=descriptors[cpu_desc[9:4]][cpu_desc[3:0]*8 +: 8];
     end else cpu_dout<=palette[cpu_pi][(2-cpu_pc)*8 +: 8];
   end
 end
 reg [17:0] fetch_addr;
 reg [7:0] fetch_data;
 wire [9:0] fd=fetch_addr-SPR, fp=fetch_addr-PAL;
 wire [7:0] fpi=fp/3;
 wire [1:0] fpc=fp%3;
 always @(posedge fast_clk) begin
   if(fetch_addr<SPR) fetch_data<=general[fetch_addr];
   else if(fetch_addr<PAL) begin
     if(fd[3:0]==5) fetch_data<=sprite_flags[fd[9:4]];
     else fetch_data<=descriptors[fd[9:4]][fd[3:0]*8 +: 8];
   end else fetch_data<=palette[fpi][(2-fpc)*8 +: 8];
 end
 // Each bank is one quarter of a line; one scheduled write per fast clock.
 reg [7:0] bg0[0:127],bg1[0:127],bg2[0:127],bg3[0:127];
 reg [8:0] sp0[0:127],sp1[0:127],sp2[0:127],sp3[0:127];
 reg [1:0] ready;
 wire [6:0] read_index={raster_y[0],pixel_x[7:2]};
 wire [7:0] bg= pixel_x[1:0]==0?bg0[read_index]:pixel_x[1:0]==1?bg1[read_index]:pixel_x[1:0]==2?bg2[read_index]:bg3[read_index];
 wire [8:0] sp= pixel_x[1:0]==0?sp0[read_index]:pixel_x[1:0]==1?sp1[read_index]:pixel_x[1:0]==2?sp2[read_index]:sp3[read_index];
 assign rgb=ready[raster_y[0]]?palette[sp[8]?sp[7:0]:bg]:24'b0;
 reg [8:0] last_y, target_y;
 reg [1:0] mode;
 reg [7:0] x;
 reg [5:0] sn;
 reg [3:0] off;
 reg [2:0] field;
 reg [7:0] ch,c0,c1,c2,c3,glyph;
 reg [127:0] descriptor;
 reg [5:0] state;
 localparam IDLE=0,CLEAR=1,BREQ=2,BWAIT=3,BGET=4,TREQ=5,TWAIT=6,TGET=7,GREQ=8,GWAIT=9,GGET=10,TDRAW=11,SLOAD=12,SCHECK=13,SWAIT=14,SGET=15,SDRAW=16,DONE=17;
 wire bank=target_y[0];
 wire [6:0] wi={bank,x[7:2]};
 wire [17:0] tile={8'b0,target_y[7:3],x[7:3]};
 wire [8:0] dy=target_y-{1'b0,descriptor[15:8]};
 wire [7:0] flags=descriptor[47:40];
 wire [2:0] gy=flags[2]?dy[3:1]:dy[2:0];
 wire [2:0] gx=flags[1]?off[3:1]:off[2:0];
 wire [8:0] dest={1'b0,descriptor[7:0]}+{5'b0,off};
 wire [6:0] si={bank,dest[7:2]};
 wire [1:0] sc=flags[3]?glyph[{~gx[2:1],1'b0}+:2]:{1'b0,glyph[3'd7-gx]};
 wire [7:0] scol=sc==1?descriptor[55:48]:sc==2?descriptor[63:56]:descriptor[71:64];
 wire [1:0] tc=mode==2?glyph[{~x[2:1],1'b0}+:2]:{1'b0,glyph[3'd7-x[2:0]]};
 wire [7:0] tcol=tc==0?c0:tc==1?c1:tc==2?c2:c3;
 task bg_write(input [7:0] value);
 begin case(x[1:0])
 0:bg0[wi]<=value;1:bg1[wi]<=value;2:bg2[wi]<=value;3:bg3[wi]<=value;
 endcase end endtask
 always @(posedge fast_clk) begin
 if(reset) begin last_y<=511;state<=IDLE;ready<=0;fetch_addr<=0;end
 else if(raster_y!=last_y) begin
   last_y<=raster_y;target_y<=raster_y==261?0:raster_y+1;
   mode<=display_mode;x<=0;state<=CLEAR;
   ready[raster_y==261?0:~raster_y[0]]<=0;
 end else case(state)
 CLEAR:begin
   case(x[1:0])
   0:sp0[wi]<=0;1:sp1[wi]<=0;2:sp2[wi]<=0;3:sp3[wi]<=0;
   endcase
   x<=x+1;
   if(x==255) begin field<=0;state<=target_y>=240?DONE:(mode==1||mode==2?TREQ:BREQ);end
 end
 BREQ:begin fetch_addr<=bitmap_base+{2'b0,target_y[7:0],x};state<=BWAIT;end
 BWAIT:state<=BGET;
 BGET:begin bg_write(fetch_data);x<=x+1;if(x==255)begin sn<=63;state<=SLOAD;end else state<=BREQ;end
 TREQ:begin
   case(field)
   0:fetch_addr<=tile;1:fetch_addr<=18'h400+tile;2:fetch_addr<=18'h800+tile;
   3:fetch_addr<=18'hc00+tile;4:fetch_addr<=18'h1000+tile;
   endcase
   state<=TWAIT;
 end
 TWAIT:state<=TGET;
 TGET:begin
   case(field) 0:ch<=fetch_data;1:c1<=fetch_data;2:c0<=fetch_data;3:c2<=fetch_data;4:c3<=fetch_data;endcase
   if(field==4 || (mode==1 && field==2))state<=GREQ;
   else begin field<=field+1;state<=TREQ;end
 end
 GREQ:begin fetch_addr<=18'h1800+{7'b0,ch,target_y[2:0]};state<=GWAIT;end
 GWAIT:state<=GGET;
 GGET:begin glyph<=fetch_data;state<=TDRAW;end
 TDRAW:begin bg_write(tcol);x<=x+1;
   if(x==255)begin sn<=63;state<=SLOAD;end
   else if(x[2:0]==7)begin field<=0;state<=TREQ;end
 end
 SLOAD:begin descriptor<={descriptors[sn][127:48],sprite_flags[sn],descriptors[sn][39:0]};state<=SCHECK;end
 SCHECK:begin
   if(flags[0] && dy<(flags[2]?16:8))begin
     fetch_addr<=descriptor[33:16]+{15'b0,gy};state<=SWAIT;
   end else if(sn==0)state<=DONE;
   else begin sn<=sn-1;state<=SLOAD;end
 end
 SWAIT:state<=SGET;
 SGET:begin glyph<=fetch_data;off<=0;state<=SDRAW;end
 SDRAW:begin
   if(dest<256 && sc!=0)case(dest[1:0])
   0:sp0[si]<={1'b1,scol};1:sp1[si]<={1'b1,scol};2:sp2[si]<={1'b1,scol};3:sp3[si]<={1'b1,scol};
   endcase
   if(off==(flags[1]?15:7))begin if(sn==0)state<=DONE;else begin sn<=sn-1;state<=SLOAD;end end
   else off<=off+1;
 end
 DONE:begin ready[bank]<=1;state<=IDLE;end
 default:state<=IDLE;
 endcase
 end
endmodule
