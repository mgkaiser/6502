`include "affine_scanout.v"
// FPGA backend. clk and fast_clk must be phase-related,
// fast_clk >= 16*pixel rate (system clk / PIXEL_DIV).
// Two synchronous VRAM ports: CPU/REU/blitter/GDC, and scheduled renderer.
// Palette, descriptors and flags are separate from general block RAM.
module VRAM_fpga(
 input clk, fast_clk, reset, input [1:0] display_mode,
 input scan_active,input [119:0] scan_config,output reg scan_miss_toggle,
 input [17:0] bitmap_base,char_base,fg_base,bg_base,color2_base,color3_base,glyph_base,
 input [10:0] scroll_x,scroll_y, input [7:0] map_width,map_height,
 input [7:0] split_line, input [1:0] split_mode, input split_enable,
 input collision_clear, input [2:0] collision_select,
 output [7:0] collisions, output collision_any,
 input blit_start,blit_fill, input [17:0] blit_src,blit_dst,
 input [15:0] blit_width,blit_height,blit_src_stride,blit_dst_stride,
 input [7:0] blit_value, output reg blit_busy,
 input [7:0] pixel_x,pixel_y, input [8:0] raster_x,raster_y,
 output [23:0] rgb, input [17:0] cpu_addr, input [7:0] cpu_din,
 output reg [7:0] cpu_dout, input cpu_we,cpu_re);
 localparam SPR=18'h3f900, PAL=18'h3fd00;
 (* ram_style="block" *) reg [7:0] general [0:260351];
 // Byte lanes permit CPU byte writes and a whole descriptor fetch.
 reg [127:0] descriptors [0:63];
 reg [23:0] palette [0:255];
 reg [7:0] sprite_flags [0:63];

 // A copy uses a synchronous read, capture, then write. Capture is not
 // blocked by a new CPU/REU access: it gets the previous port read.
 // Fill uses one available port clock per byte. Both retain forward
 // row-major semantics, mask addresses to 18 bits, and yield to CPU/REU.
 localparam BL_READ=0,BL_CAPTURE=1,BL_WRITE=2;
 reg [1:0] blit_phase;
 reg [17:0] bs,bd,bsrow,bdrow;
 reg [15:0] bxcount,bycount,bw,bh,bss,bds;
 reg bf;
 reg [7:0] bv,blit_data;
 wire port_free=!cpu_we&&!cpu_re&&!reset;
 wire blit_rd=blit_busy&&port_free&&blit_phase==BL_READ;
 wire blit_wr=blit_busy&&port_free&&blit_phase==BL_WRITE;
 wire [17:0] port_addr=blit_rd?bs:blit_wr?bd:cpu_addr;
 wire [7:0] port_din=blit_wr?(bf?bv:blit_data):cpu_din;
 wire port_we=cpu_we||blit_wr,port_re=cpu_re||blit_rd;
 always @(posedge clk) begin
   if(reset) begin blit_busy<=0;blit_phase<=BL_READ;end
   else if(blit_start&&!blit_busy&&blit_width!=0&&blit_height!=0) begin
     blit_busy<=1;blit_phase<=blit_fill?BL_WRITE:BL_READ;
     bs<=blit_src;bd<=blit_dst;bsrow<=blit_src;bdrow<=blit_dst;
     bxcount<=0;bycount<=0;bw<=blit_width;bh<=blit_height;
     bss<=blit_src_stride;bds<=blit_dst_stride;bf<=blit_fill;bv<=blit_value;
   end else if(blit_rd) blit_phase<=BL_CAPTURE;
   else if(blit_busy&&blit_phase==BL_CAPTURE) begin
     blit_data<=cpu_dout;blit_phase<=BL_WRITE;
   end else if(blit_wr) begin
     blit_phase<=bf?BL_WRITE:BL_READ;
     if(bxcount==bw-16'd1) begin
       bxcount<=0;bycount<=bycount+16'd1;
       bsrow<=bsrow+{2'b0,bss};bdrow<=bdrow+{2'b0,bds};
       bs<=bsrow+{2'b0,bss};bd<=bdrow+{2'b0,bds};
       if(bycount==bh-16'd1)blit_busy<=0;
     end else begin bxcount<=bxcount+16'd1;bs<=bs+18'd1;bd<=bd+18'd1;end
   end
 end
 integer r;
 wire [9:0] port_desc=port_addr-SPR;
 wire [9:0] port_pal=port_addr-PAL;
 wire [7:0] port_pi=port_pal/3;
 wire [1:0] port_pc=port_pal%3;
 always @(posedge clk) begin
   if(reset) begin
     for(r=0;r<64;r=r+1) sprite_flags[r]<=0;
   end
   else if(port_we) begin
     if(port_addr<SPR) general[port_addr]<=port_din;
     else if(port_addr<PAL) begin
       descriptors[port_desc[9:4]][port_desc[3:0]*8 +: 8]<=port_din;
       if(port_desc[3:0]==5) sprite_flags[port_desc[9:4]]<=port_din;
     end else palette[port_pi][(2-port_pc)*8 +: 8]<=port_din;
   end
   if(port_re&&!reset) begin
     if(port_addr<SPR) cpu_dout<=general[port_addr];
     else if(port_addr<PAL) begin
       if(port_desc[3:0]==5) cpu_dout<=sprite_flags[port_desc[9:4]];
       else cpu_dout<=descriptors[port_desc[9:4]][port_desc[3:0]*8 +: 8];
     end else cpu_dout<=palette[port_pi][(2-port_pc)*8 +: 8];
   end
 end
 // One independent synchronous renderer fetch port.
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

 // Each bank is one quarter of a line; one scheduled write per fast
 // clock. Background entry = opaque bit + palette index.
 // Sprite entry = valid, behind-background, 6-bit owner, palette index.
 reg [8:0] bg0[0:127],bg1[0:127],bg2[0:127],bg3[0:127];
 reg [15:0] sp0[0:127],sp1[0:127],sp2[0:127],sp3[0:127];
 reg [1:0] ready;
 wire [6:0] read_index={raster_y[0],pixel_x[7:2]};
 wire [8:0] bg=pixel_x[1:0]==0?bg0[read_index]:pixel_x[1:0]==1?bg1[read_index]:pixel_x[1:0]==2?bg2[read_index]:bg3[read_index];
 wire [15:0] sp=pixel_x[1:0]==0?sp0[read_index]:pixel_x[1:0]==1?sp1[read_index]:pixel_x[1:0]==2?sp2[read_index]:sp3[read_index];
 wire [7:0] composite=sp[15]&&!(sp[14]&&bg[8])?sp[7:0]:bg[7:0];
 assign rgb=ready[raster_y[0]]?palette[composite]:24'b0;

 // Collision bits are accumulated in renderer order, then delivered as
 // a stable line-completion mailbox to clk. The toggle synchronizer
 // allows the 64-bit payload to settle before it is consumed. A mailbox
 // is held until the next completed line (far longer than two clk ticks).
 // Sticky clear/IRQ live only in clk; no multi-clock writes to the bitmap.
 reg [63:0] line_collisions,collision_mailbox,collision_bits;
 reg collision_toggle;
 (* ASYNC_REG="TRUE" *) reg collision_sync1,collision_sync2;
 reg collision_seen;
 wire collision_arrived=collision_sync2!=collision_seen;
 assign collisions=collision_bits[{collision_select,3'b000}+:8];
 assign collision_any=|collision_bits;
 always @(posedge clk) begin
   if(reset) begin
     collision_sync1<=0;collision_sync2<=0;collision_seen<=0;collision_bits<=0;
   end else begin
     collision_sync1<=collision_toggle;collision_sync2<=collision_sync1;
     collision_seen<=collision_sync2;
     collision_bits<=(collision_clear?64'b0:collision_bits)|(collision_arrived?collision_mailbox:64'b0);
   end
 end

 reg [8:0] last_y,target_y;
 wire [8:0] next_y=raster_y==9'd261 ?9'd0:raster_y+9'd1;
 reg [1:0] mode;
 // Capture mode, bases and scrolling at line start. Changes during a
 // line may tear; identical static content is independent of host timing.
 reg [17:0] line_bitmap,line_char,line_fg,line_bg,line_c2,line_c3,line_glyph;
 reg [10:0] line_scroll_x;
 reg [11:0] world_y;
 reg [8:0] line_mw,line_mh,tile_col,tile_row_index;
 reg [17:0] tile_row;
 reg [7:0] bitmap_y;
 reg [7:0] x;
 reg [5:0] sn;
 reg [3:0] off;
 reg [2:0] field;
 reg [7:0] ch,c0,c1,c2,c3,glyph;
 reg [127:0] descriptor;
 reg [5:0] state;
 localparam IDLE=0,CLEAR=1,BREQ=2,BWAIT=3,BGET=4,TREQ=5,TWAIT=6,TGET=7,
 GREQ=8,GWAIT=9,GGET=10,TDRAW=11,SLOAD=12,SCHECK=13,SWAIT=14,SGET=15,
 SDRAW=16,DONE=17,SETUP=18,ROW_SETUP=19,
 ACREQ=20,ACWAIT=21,ACGET=22,ALATCH=23,AREQ=24,AWAIT=25,AGET=26;
 reg line_affine;
 reg [3:0] scan_field;
 reg [127:0] scan_row;
 reg signed [47:0] scan_u,scan_v,scan_du,scan_dv;
 wire scan_sample_valid;
 wire [17:0] scan_addr;
 mgk_texture_address scan_mapper(.u(scan_u),.v(scan_v),
   .texture_base(scan_config[24+:24]),.width(scan_config[48+:16]),
   .height(scan_config[64+:16]),.stride(scan_config[80+:16]),.flags(scan_config[0+:8]),
   .valid(scan_sample_valid),.address(scan_addr));
 wire bank=target_y[0];
 wire [6:0] wi={bank,x[7:2]};
 wire [7:0] bitmap_x=line_scroll_x[7:0]+x;
 wire [2:0] tile_x=line_scroll_x[2:0]+x[2:0];
 wire [17:0] tile=tile_row+{9'b0,tile_col};
 wire [8:0] dy=target_y-{1'b0,descriptor[15:8]};
 wire [7:0] flags=descriptor[47:40];
 wire [2:0] gy0=flags[2]?dy[3:1]:dy[2:0];
 wire [2:0] gx0=flags[1]?off[3:1]:off[2:0];
 wire [2:0] gy=flags[5]?~gy0:gy0;
 wire [2:0] gx=flags[4]?~gx0:gx0;
 wire [8:0] dest={1'b0,descriptor[7:0]}+{5'b0,off};
 wire [6:0] si={bank,dest[7:2]};
 wire [15:0] prior=dest[1:0]==0?sp0[si]:dest[1:0]==1?sp1[si]:dest[1:0]==2?sp2[si]:sp3[si];
 wire [1:0] sc=flags[3]?glyph[{~gx[2:1],1'b0}+:2]:{1'b0,glyph[3'd7-gx]};
 wire [7:0] scol=sc==1?descriptor[55:48]:sc==2?descriptor[63:56]:descriptor[71:64];
 wire [1:0] tc=mode==2?glyph[{~tile_x[2:1],1'b0}+:2]:{1'b0,glyph[3'd7-tile_x]};
 wire [7:0] tcol=tc==0?c0:tc==1?c1:tc==2?c2:c3;
 task bg_write(input [7:0] value,input opaque);
 begin case(x[1:0])
 0:bg0[wi]<={opaque,value};1:bg1[wi]<={opaque,value};
 2:bg2[wi]<={opaque,value};3:bg3[wi]<={opaque,value};
 endcase end endtask
 always @(posedge fast_clk) begin
 if(reset) begin
   last_y<=511;state<=IDLE;ready<=0;fetch_addr<=0;
   line_collisions<=0;collision_mailbox<=0;collision_toggle<=0;scan_miss_toggle<=0;line_affine<=0;
 end else if(raster_y!=last_y) begin
   if(target_y==raster_y&&target_y<240&&mode==3&&state!=IDLE)
     scan_miss_toggle<=~scan_miss_toggle;
   last_y<=raster_y;target_y<=next_y;line_affine<=scan_active;
   mode<=split_enable&&next_y>={1'b0,split_line}?split_mode:display_mode;
   line_bitmap<=bitmap_base;line_char<=char_base;line_fg<=fg_base;line_bg<=bg_base;
   line_c2<=color2_base;line_c3<=color3_base;line_glyph<=glyph_base;
   line_scroll_x<=scroll_x;world_y<={1'b0,scroll_y}+{3'b0,next_y};
   line_mw<=map_width==0?9'd256:{1'b0,map_width};
   line_mh<=map_height==0?9'd256:{1'b0,map_height};
   x<=0;state<=SETUP;ready[next_y[0]]<=0;line_collisions<=0;
 end else case(state)
 // Compute wrap and row offset once per line, not per rendered pixel.
 SETUP:begin
   bitmap_y<=world_y%12'd240;
   tile_col<={1'b0,line_scroll_x[10:3]}%line_mw;
   tile_row_index<=world_y[11:3]%line_mh;
   state<=ROW_SETUP;
 end
 ROW_SETUP:begin tile_row<={9'b0,tile_row_index}*{9'b0,line_mw};state<=CLEAR;end
 CLEAR:begin
   case(x[1:0])
   0:sp0[wi]<=0;1:sp1[wi]<=0;2:sp2[wi]<=0;3:sp3[wi]<=0;
   endcase
   x<=x+1;
   if(x==255) begin field<=0;scan_field<=0;state<=target_y>=240?DONE:(mode==3?(line_affine?ACREQ:AREQ):(mode==1||mode==2?TREQ:BREQ));end
 end
 // Read all sixteen row bytes on the renderer port, then step the
 // signed coordinates by addition. No CPU/REU/GDC port contention.
 ACREQ:begin fetch_addr<=scan_config[113:96]+{5'b0,target_y,4'b0}+{14'b0,scan_field};state<=ACWAIT;end
 ACWAIT:state<=ACGET;
 ACGET:begin
   scan_row[{scan_field,3'b0}+:8]<=fetch_data;
   if(scan_field==15)state<=ALATCH;else begin scan_field<=scan_field+1;state<=ACREQ;end
 end
 ALATCH:begin
   scan_u<={{16{scan_row[31]}},scan_row[31:0]};scan_v<={{16{scan_row[63]}},scan_row[63:32]};
   scan_du<={{16{scan_row[95]}},scan_row[95:64]};scan_dv<={{16{scan_row[127]}},scan_row[127:96]};
   state<=AREQ;
 end
 AREQ:begin
   if(!line_affine||!scan_sample_valid)begin
     bg_write(scan_config[16+:8],1'b0);x<=x+1;scan_u<=scan_u+scan_du;scan_v<=scan_v+scan_dv;
     if(x==255)begin sn<=63;state<=SLOAD;end
   end else begin fetch_addr<=scan_addr;state<=AWAIT;end
 end
 AWAIT:state<=AGET;
 AGET:begin
   if(scan_config[0]&&fetch_data==scan_config[8+:8])bg_write(scan_config[16+:8],1'b0);
   else bg_write(fetch_data,1'b1);
   x<=x+1;scan_u<=scan_u+scan_du;scan_v<=scan_v+scan_dv;
   if(x==255)begin sn<=63;state<=SLOAD;end else state<=AREQ;
 end
 BREQ:begin fetch_addr<=line_bitmap+{2'b0,bitmap_y,bitmap_x};state<=BWAIT;end
 BWAIT:state<=BGET;
 BGET:begin bg_write(fetch_data,fetch_data!=0);x<=x+1;if(x==255)begin sn<=63;state<=SLOAD;end else state<=BREQ;end
 TREQ:begin
   case(field)
   0:fetch_addr<=line_char+tile;1:fetch_addr<=line_fg+tile;2:fetch_addr<=line_bg+tile;
   3:fetch_addr<=line_c2+tile;4:fetch_addr<=line_c3+tile;
   default:fetch_addr<=0;
   endcase
   state<=TWAIT;
 end
 TWAIT:state<=TGET;
 TGET:begin
   case(field) 0:ch<=fetch_data;1:c1<=fetch_data;2:c0<=fetch_data;3:c2<=fetch_data;4:c3<=fetch_data;default:;endcase
   if(field==4 || (mode==1 && field==2))state<=GREQ;
   else begin field<=field+1;state<=TREQ;end
 end
 GREQ:begin fetch_addr<=line_glyph+{7'b0,ch,world_y[2:0]};state<=GWAIT;end
 GWAIT:state<=GGET;
 GGET:begin glyph<=fetch_data;state<=TDRAW;end
 TDRAW:begin
   bg_write(tcol,tc!=0);x<=x+1;
   if(x==255)begin sn<=63;state<=SLOAD;end
   else if(tile_x==7)begin
     tile_col<=tile_col==line_mw-9'd1 ?9'd0:tile_col+9'd1;
     field<=0;state<=TREQ;
   end
 end
 SLOAD:begin descriptor<={descriptors[sn][127:48],sprite_flags[sn],descriptors[sn][39:0]};state<=SCHECK;end
 SCHECK:begin
   if(flags[0] && dy<(flags[2]?9'd16:9'd8))begin
     fetch_addr<=descriptor[33:16]+{15'b0,gy};state<=SWAIT;
   end else if(sn==0)state<=DONE;
   else begin sn<=sn-1;state<=SLOAD;end
 end
 SWAIT:state<=SGET;
 SGET:begin glyph<=fetch_data;off<=0;state<=SDRAW;end
 SDRAW:begin
   if(dest<9'd256 && sc!=0)begin
     if(prior[15])begin
       line_collisions[sn]<=1;
       line_collisions[prior[13:8]]<=1;
     end
     case(dest[1:0])
     0:sp0[si]<={1'b1,flags[6],sn,scol};1:sp1[si]<={1'b1,flags[6],sn,scol};
     2:sp2[si]<={1'b1,flags[6],sn,scol};3:sp3[si]<={1'b1,flags[6],sn,scol};
     endcase
   end
   if(off==(flags[1]?15:7))begin if(sn==0)state<=DONE;else begin sn<=sn-1;state<=SLOAD;end end
   else off<=off+1;
 end
 DONE:begin
   if(target_y<240)begin
     ready[bank]<=1;
     if(|line_collisions)begin collision_mailbox<=line_collisions;collision_toggle<=~collision_toggle;end
   end
   state<=IDLE;
 end
 default:state<=IDLE;
 endcase
 end
endmodule
