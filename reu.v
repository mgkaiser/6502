`ifndef MGK_REU_H
`include "geometry_bulk.v"
`include "geometry_polygon.v"
`include "viewport_clip.v"
`define MGK_REU_H
// Standalone DMA engine, synchronous memory bus. Grant must remain high
// for the entire transaction; arbiter must isolate CPU writes while granted.
module mgk_reu #(parameter A=18)(
 input clk,reset,cs,we,input [3:0] addr,input [7:0] din,
 output reg [7:0] dout,output busy,output reg event_irq,
 input grant,output [15:0] ram_addr,output [7:0] ram_din,
 input [7:0] ram_dout,output ram_we,output ram_request,
 output vram_request, vram_we, output [17:0] vram_addr,
 output [7:0] vram_din,input [7:0] vram_dout,input vram_grant,input list_request,input [23:0] list_addr,output [7:0] list_data,output list_valid,list_error,output auto_start,output [23:0] auto_addr,output [15:0] auto_length,input auto_ready,input auto_done,input auto_error,output auto_present,output [1:0] auto_page);
 reg [7:0] mem [0:(1<<A)-1];
 assign list_error=list_request && ({1'b0,list_addr}>=(25'd1<<A));
 reg list_ready;
 reg [7:0] list_byte;
 assign list_valid=list_ready && list_request && !list_error;
 assign list_data=list_byte;
 always @(posedge clk) begin
   if(reset) begin list_ready<=0;list_byte<=0;end
   else if(list_ready) list_ready<=0;
   else if(list_request && (!busy||geom_cfg_state==29) && !list_error) begin
     list_byte<=mem[list_addr[A-1:0]];
     list_ready<=1;
   end
 end
 reg [15:0] host_cfg,host;
 reg [23:0] reu_cfg,offset;
 reg [15:0] len_cfg;
 reg [16:0] remaining;
 reg [7:0] fill_cfg,fill_byte;
 reg [2:0] operation;
 reg [1:0] vram_hi;
 reg [17:0] video_addr;
 wire [18:0] video_end={1'b0,vram_hi,host_cfg}+length;
 reg irq_enable,done,error;
 reg [2:0] state;
 localparam IDLE=0,READ=1,WRITE=2;
 wire [16:0] length = len_cfg==0 ? 17'd65536 : {1'b0,len_cfg};
 wire [24:0] reu_end={1'b0,reu_cfg}+{8'b0,length};
 wire [16:0] host_end={1'b0,host_cfg}+length;
`ifdef MGK1_NO_GEOMETRY
 wire [4:0] geom_cfg_state=0;
 reg geom_error_latch;
 wire geom_done_latch=0;
 assign auto_start=0; assign auto_addr=0; assign auto_length=0; assign auto_present=0; assign auto_page=0;
 assign busy=state!=IDLE;
 always @(posedge clk) begin
  if(reset) geom_error_latch<=0;
  else if(cs && we && !busy) begin
   if((addr==0 && din[2]) || (addr==1 && din[7])) geom_error_latch<=0;
   if(addr==15 && din[7]) geom_error_latch<=1;
  end
 end
`else
 reg [4:0] geom_cfg_state;
 reg scene_mode,scene_sort,sort_pass;
 reg [8:0] sort_face,sort_scan;
 reg [7:0] sort_best;
 reg sort_found;
 reg signed [39:0] sort_best_depth,sort_max;
 reg signed [39:0] sort_depth[0:255];
 reg [255:0] sort_used;
 reg [4:0] sort_vertex;
 reg [15:0] scene_left;
 reg [23:0] scene_src,scene_dst;
 reg [4:0] scene_n;
 reg [7:0] scene_color;
 wire scene_light=scene_mode&&geom_desc[351];
 assign auto_start=geom_cfg_state==28;
 assign auto_addr=geom_desc[24+:24];
 assign auto_length=scene_dst-geom_desc[24+:24]+24'd1;
 assign auto_present=scene_mode&&geom_desc[348];
 assign auto_page=surface_base[17:16];
 wire scene_auto=scene_mode&&geom_desc[349];
 wire scene_objects=scene_mode&&geom_desc[350];
 wire [23:0] surface_base={4'b0,geom_desc[347:344],geom_desc[343:328]};
 wire [23:0] face_stride=scene_objects?24'd122:24'd98;
 wire [191:0] object_transform;
 wire [7:0] transform_load=geom_cfg_state==24?mem[scene_src+24'd98+{19'b0,object_byte}]:8'd0;
 genvar ot_lane;
 generate for(ot_lane=0;ot_lane<24;ot_lane=ot_lane+1) begin : transform_storage
  reg [7:0] value;
  assign object_transform[ot_lane*8+:8]=value;
  always @(posedge clk) begin
   if(reset) value<=0;
   else if(geom_cfg_state==24 && object_byte==ot_lane) value<=transform_load;
  end
 end endgenerate
 reg [4:0] object_byte,object_vertex;
 wire object_busy,object_done,object_error;
 wire [47:0] object_result;
`ifdef MGK1_NO_OBJECT
 assign object_busy=0; assign object_done=0; assign object_error=1; assign object_result=0;
`else
 mgk_geometry_accel object_mac(clk,reset,geom_cfg_state==25,object_transform[143:0],(geom_cfg_state==25?poly_vertices[object_vertex*48+:48]:48'd0),object_transform[191:144],object_busy,object_done,object_error,object_result);
`endif
 wire [4:0] input_count=scene_mode?scene_n:geom_desc[48+:5];
 wire [24:0] scene_src_end={1'b0,geom_desc[0+:24]}+({9'b0,geom_desc[48+:16]}*{1'b0,face_stride});
 wire [24:0] scene_dst_end={1'b0,geom_desc[24+:24]}+({9'b0,geom_desc[48+:16]}*25'd64)+25'd10;
 wire [7:0] clear_byte=gdc_index==0?8'd2:gdc_index==3?8'd255:gdc_index==4?8'd239:gdc_index==5?geom_desc[320+:8]:gdc_index==6?geom_desc[328+:8]:gdc_index==7?geom_desc[336+:8]:gdc_index==8?surface_base[23:16]:8'd0;
 reg geom_polygon_mode,poly_start,poly_cull,poly_view,view_start,poly_gdc;
 reg [7:0] gdc_index;
 wire split=final_count>16;
 wire [7:0] first_len=split?8'd41:8'd9+{2'b0,final_count,1'b0};
 wire [7:0] second_len=8'd9+(({3'b0,final_count}-8'd14)<<1);
 wire [7:0] list_len=final_count<3?0:first_len+(split?second_len:0);
 reg [7:0] gdc_byte;
 always @* begin
 gdc_byte=0;
 if(geom_cfg_state==13) begin : active_serialization
 reg second;
 reg [7:0] field;
 second=split&&gdc_index>=first_len;
 field=second?gdc_index-first_len:gdc_index;
 if(gdc_index==list_len)gdc_byte=8'hff;
 else case(field)
 0:gdc_byte=5;
 1:gdc_byte=second?{3'b0,final_count}-8'd14:split?8'd16:{3'b0,final_count};
 5:begin
 if(scene_mode && scene_light) begin : active_lighting
 reg signed [16:0] ux,uy,uz,vx,vy,vz;
 reg signed [34:0] nx,ny,nz;
 reg [34:0] ax,ay,az;
 reg [36:0] norm;
 reg [38:0] light4,norm3;
 reg [1:0] shade;
 ux=$signed(poly_vertices[48+:16])-$signed(poly_vertices[0+:16]);
 uy=$signed(poly_vertices[64+:16])-$signed(poly_vertices[16+:16]);
 uz=$signed(poly_vertices[80+:16])-$signed(poly_vertices[32+:16]);
 vx=$signed(poly_vertices[96+:16])-$signed(poly_vertices[0+:16]);
 vy=$signed(poly_vertices[112+:16])-$signed(poly_vertices[16+:16]);
 vz=$signed(poly_vertices[128+:16])-$signed(poly_vertices[32+:16]);
 nx=uy*vz-uz*vy;ny=uz*vx-ux*vz;nz=ux*vy-uy*vx;
 ax=nx[34]?-nx:nx;ay=ny[34]?-ny:ny;az=nz[34]?-nz:nz;
 norm={2'b0,ax}+{2'b0,ay}+{2'b0,az};
 light4={2'b0,az,2'b0};
 norm3={2'b0,norm}+({2'b0,norm}<<1);
 shade=(!nz[34]||norm==0)?2'd0:light4>=norm3?2'd3:light4>=({2'b0,norm}<<1)?2'd2:light4>={2'b0,norm}?2'd1:2'd0;
 gdc_byte={scene_color[7:2],shade};
 end else gdc_byte=scene_mode?scene_color:geom_desc[320+:8];
 end
 6:gdc_byte=geom_desc[328+:8];
 7:gdc_byte=geom_desc[336+:8];
 8:gdc_byte=scene_mode?surface_base[23:16]:geom_desc[344+:8];
 default:if(field>=9) begin : active_vertex
 reg [7:0] vertex_num,vertex_idx;
 vertex_num=(field-8'd9)>>1;
 vertex_idx=second&&vertex_num!=0?vertex_num+8'd14:vertex_num;
 gdc_byte=result_byte({6'b0,vertex_idx}*14'd48+(field[0]?14'd0:14'd16));
 end
 endcase
 end
 end
 reg [6:0] poly_index;
 wire [767:0] poly_vertices;
 // Independent byte lanes avoid whole-vector read/modify/write on indexed loads.
 wire [7:0] vertex_load=geom_cfg_state==5?mem[(scene_mode?scene_src+24'd2:geom_desc[0+:24])+{17'b0,poly_index}]:8'd0;
 genvar pv_lane;
 generate for(pv_lane=0;pv_lane<96;pv_lane=pv_lane+1) begin : vertex_storage
  reg [7:0] value;
  assign poly_vertices[pv_lane*8+:8]=value;
  always @(posedge clk) begin
   if(reset || (geom_cfg_state==2 && !scene_mode && geom_polygon_mode && !(geom_desc[48+:16]<3||geom_desc[48+:16]>16||poly_src_end>(25'd1<<A)||poly_dst_end>(25'd1<<A)||(poly_gdc&&({1'b0,geom_desc[328+:24]}+25'd61440>25'd262144)))) || geom_cfg_state==16) value<=0;
   else if(geom_cfg_state==5 && poly_index==pv_lane) value<=vertex_load;
   else if(geom_cfg_state==26 && !object_busy && !object_error && object_done && object_vertex==pv_lane/6) value<=object_result[(pv_lane%6)*8+:8];
  end
 end endgenerate
 wire poly_busy,poly_done,poly_error;
 wire [4:0] poly_count;
 wire [815:0] poly_result;
 wire view_busy,view_done,view_error;
 wire [4:0] view_count;
 wire [1007:0] view_result;
 wire [4:0] final_count=poly_view?view_count:poly_count;
 function [7:0] result_byte;
 input [13:0] bit_index;
 begin
 if(poly_view) result_byte=view_result[bit_index+:8];
 else if(bit_index<816) result_byte=poly_result[bit_index+:8];
 else result_byte=8'b0;
 end
 endfunction
`ifdef MGK1_NO_VIEWPORT
 assign view_busy=0; assign view_done=0; assign view_error=1; assign view_count=0; assign view_result=0;
`else
 mgk_viewport_clip viewport(clk,reset,view_start,poly_count,poly_result,view_busy,view_done,view_error,view_count,view_result);
`endif
 wire [24:0] poly_src_end={1'b0,geom_desc[0+:24]}+({9'b0,geom_desc[48+:16]}*25'd6);
 wire [24:0] poly_dst_end={1'b0,geom_desc[24+:24]}+(poly_gdc?25'd127:poly_view?25'd127:25'd103);
 wire [7:0] poly_write_byte=geom_cfg_state==9?(poly_index==0?{3'b0,final_count}:result_byte(({7'b0,poly_index}-14'd1)*14'd8)):8'd0;
`ifdef MGK1_NO_POLYGON
 assign poly_busy=0; assign poly_done=0; assign poly_error=1; assign poly_count=0; assign poly_result=0;
`else
 mgk_geometry_polygon polygon(clk,reset,poly_start,input_count,poly_vertices,geom_desc[64+:144],geom_desc[208+:48],geom_desc[256+:16],geom_desc[272+:16],geom_desc[288+:16],geom_desc[304+:16],poly_cull,poly_busy,poly_done,poly_error,poly_count,poly_result);
`endif
 reg [17:0] geom_desc_ptr;
 reg [5:0] geom_desc_index;
 wire [351:0] geom_desc;
 wire [7:0] descriptor_load=geom_cfg_state==1?mem[geom_desc_ptr+geom_desc_index]:8'd0;
 genvar gd_lane;
 generate for(gd_lane=0;gd_lane<44;gd_lane=gd_lane+1) begin : descriptor_storage
  reg [7:0] value;
  assign geom_desc[gd_lane*8+:8]=value;
  always @(posedge clk) begin
   if(reset) value<=0;
   else if(geom_cfg_state==1 && geom_desc_index==gd_lane) value<=descriptor_load;
  end
 end endgenerate
 reg geom_project_mode;
 reg geom_start,geom_done_latch,geom_error_latch;
 wire geom_bulk_busy,geom_bulk_done,geom_bulk_error;
 wire geom_mem_request,geom_mem_write;
 wire [23:0] geom_mem_addr;
 wire [7:0] geom_mem_wdata;
 wire [7:0] geom_mem_rdata=(geom_mem_request && !geom_mem_write && !geom_mem_fault)?mem[geom_mem_addr[A-1:0]]:8'd0;
 wire geom_mem_fault=geom_mem_request && (geom_mem_addr >= (24'd1<<A));
 assign busy=(state!=IDLE)||(geom_cfg_state!=0)||geom_bulk_busy;
`ifdef MGK1_NO_BULK
 assign geom_bulk_busy=0; assign geom_bulk_done=0; assign geom_bulk_error=1; assign geom_mem_request=0; assign geom_mem_write=0; assign geom_mem_addr=0; assign geom_mem_wdata=0;
`else
 mgk_geometry_bulk #(.A(A)) geometry_bulk(.clk(clk),.reset(reset),.start(geom_start),
  .source(geom_desc[0+:24]),.destination(geom_desc[24+:24]),.count(geom_desc[48+:16]),
  .matrix(geom_desc[64+:144]),.translation(geom_desc[208+:48]),
  .busy(geom_bulk_busy),.done(geom_bulk_done),.error(geom_bulk_error),.completed(),
  .request(geom_mem_request),.write(geom_mem_write),.address(geom_mem_addr),.wdata(geom_mem_wdata),
  .rdata(geom_mem_rdata),.ready(geom_mem_request),.fault(geom_mem_fault),.project_enable(geom_project_mode),.focal(geom_desc[256+:16]),.near_z(geom_desc[272+:16]),.center_x(geom_desc[288+:16]),.center_y(geom_desc[304+:16]));
`endif
`endif
 assign ram_request=(state!=IDLE) && operation<2;
 assign ram_addr=host;
 assign vram_addr=video_addr;
 assign vram_din=reu_read;
 assign vram_request=!reset && ((operation==3 && state==READ)||(operation==4 && state==WRITE));
 assign vram_we=operation==4;
 reg [7:0] reu_read;
 assign ram_din=reu_read;
 assign ram_we=!reset && grant && state==WRITE && operation==1;
 always @* begin
  case(addr)
   0:dout={5'b0,(error|geom_error_latch),(done|geom_done_latch),busy};
   1:dout=0;
   2:dout=host_cfg[7:0];3:dout=host_cfg[15:8];
   4:dout=reu_cfg[7:0];5:dout=reu_cfg[15:8];6:dout=reu_cfg[23:16];
   7:dout=len_cfg[7:0];8:dout=len_cfg[15:8];
   9:dout={6'b0,vram_hi};
   10:dout={7'b0,irq_enable};11:dout=fill_cfg;
   12:dout=A;
   default:dout=8'hff;
  endcase
 end
 always @(posedge clk) begin
  event_irq<=0;
  if(reset) begin
   state<=IDLE;vram_hi<=0;video_addr<=0;host_cfg<=0;reu_cfg<=0;len_cfg<=0;fill_cfg<=0;
   irq_enable<=0;done<=0;error<=0;host<=0;offset<=0;
   remaining<=0;operation<=0;fill_byte<=0;reu_read<=0;
  end else begin
   if(cs && we && !busy) case(addr)
    0:begin if(din[1])done<=0;if(din[2])error<=0;end
    1:if(din[7]) begin
     done<=0;error<=0;
     if(din[6:0]>4 || reu_end>(25'd1<<A) ||
        (din[6:0]<2 && host_end>17'h0bf00) ||
        (din[6:0]>=3 && video_end>19'h40000)) begin
      error<=1;event_irq<=irq_enable;
     end else begin
      host<=host_cfg;offset<=reu_cfg;remaining<=length;
      operation<=din[2:0];video_addr<={vram_hi,host_cfg};fill_byte<=fill_cfg;state<=READ;
     end
    end
    15:if(din[7]) begin done<=0;error<=0;end
    2:host_cfg[7:0]<=din;3:host_cfg[15:8]<=din;
    4:reu_cfg[7:0]<=din;5:reu_cfg[15:8]<=din;6:reu_cfg[23:16]<=din;
    7:len_cfg[7:0]<=din;8:len_cfg[15:8]<=din;
    9:vram_hi<=din[1:0];
    10:irq_enable<=din[0];11:fill_cfg<=din;
    default:;
   endcase
`ifndef MGK1_NO_GEOMETRY
   if(geom_cfg_state==13) mem[(scene_mode?scene_dst:geom_desc[24+:24])+{16'b0,gdc_index}]<=gdc_byte;
   if(geom_cfg_state==14)mem[scene_dst+{16'b0,gdc_index}]<=clear_byte;
   if(geom_cfg_state==19)mem[scene_dst]<=8'hff;
   if(geom_cfg_state==9) mem[geom_desc[24+:24]+{17'b0,poly_index}]<=poly_write_byte;
   if(geom_mem_request && geom_mem_write && !geom_mem_fault) mem[geom_mem_addr[A-1:0]]<=geom_mem_wdata;
`endif
   if((operation<2 && grant) || operation==2 ||
      (operation==3 && (state==WRITE || vram_grant)) ||
      (operation==4 && (state==READ || vram_grant))) case(state)
    READ:begin
     if(operation==1 || operation==4)reu_read<=mem[offset[A-1:0]];
     state<=WRITE;
    end
    WRITE:begin
     if(operation==0)mem[offset[A-1:0]]<=ram_dout;
     if(operation==3)mem[offset[A-1:0]]<=vram_dout;
     if(operation==2)mem[offset[A-1:0]]<=fill_byte;
     if(remaining==1)begin state<=IDLE;done<=1;event_irq<=irq_enable;remaining<=0;end
     else begin remaining<=remaining-1;host<=host+1;video_addr<=video_addr+1;offset<=offset+1;state<=READ;end
    end
    default:;
   endcase
  end
 end
`ifndef MGK1_NO_GEOMETRY
always @(posedge clk) begin
 if(reset) begin geom_cfg_state<=0;scene_mode<=0;object_byte<=0;object_vertex<=0;scene_sort<=0;sort_pass<=0;sort_face<=0;sort_scan<=0;sort_best<=0;sort_found<=0;sort_best_depth<=0;sort_max<=0;sort_used<=0;sort_vertex<=0;scene_left<=0;scene_src<=0;scene_dst<=0;scene_n<=0;scene_color<=0;geom_polygon_mode<=0;poly_cull<=0;poly_view<=0;poly_gdc<=0;gdc_index<=0;view_start<=0;poly_start<=0;poly_index<=0;geom_desc_ptr<=0;geom_desc_index<=0;geom_project_mode<=0;geom_start<=0;geom_done_latch<=0;geom_error_latch<=0;end
 else begin
  geom_start<=0;poly_start<=0;view_start<=0;
  if(cs && we && !busy) case(addr)
   0:begin if(din[1])geom_done_latch<=0;if(din[2])geom_error_latch<=0;end
   1:if(din[7]) begin geom_done_latch<=0;geom_error_latch<=0;end
   13:geom_desc_ptr[7:0]<=din;
   14:geom_desc_ptr[15:8]<=din;
   15:begin geom_desc_ptr[17:16]<=din[1:0]; if(din[7]) begin scene_mode<=din[6]&&din[5]&&din[2];scene_sort<=din[3];geom_project_mode<=din[6]||din[5];geom_polygon_mode<=din[5];poly_cull<=din[4];poly_view<=din[3]||(din[5]&&din[2]);poly_gdc<=din[5]&&din[2];geom_done_latch<=0;geom_error_latch<=0;geom_desc_index<=0; if(({1'b0,din[1:0],geom_desc_ptr[15:0]}+ ((din[5]&&din[2])?25'd44:(din[6]||din[5])?25'd40:25'd32))>(25'd1<<A)) geom_error_latch<=1; else geom_cfg_state<=1; end end
  endcase
  case(geom_cfg_state)
   1:begin  if(geom_desc_index==(poly_gdc?6'd43:geom_project_mode?6'd39:6'd31)) geom_cfg_state<=2; else geom_desc_index<=geom_desc_index+1'b1; end
   2:if(scene_mode)begin
    if((auto_present&&(!scene_auto||surface_base[15:0]!=0||surface_base[23:16]>2))||geom_desc[48+:16]==0||geom_desc[48+:16]>256||scene_src_end>(25'd1<<A)||scene_dst_end>(25'd1<<A)||({1'b0,surface_base}+25'd61440>25'd262144)||(({1'b0,geom_desc[0+:24]}<scene_dst_end)&&({1'b0,geom_desc[24+:24]}<scene_src_end)))begin geom_error_latch<=1;geom_cfg_state<=0;end
    else begin scene_left<=geom_desc[48+:16];scene_src<=geom_desc[0+:24];scene_dst<=geom_desc[24+:24];gdc_index<=0;sort_pass<=scene_sort;sort_face<=0;sort_used<=0;geom_cfg_state<=scene_sort?15:14;end
   end else if(geom_polygon_mode) begin
    if(geom_desc[48+:16]<3||geom_desc[48+:16]>16||poly_src_end>(25'd1<<A)||poly_dst_end>(25'd1<<A)||(poly_gdc&&({1'b0,geom_desc[328+:24]}+25'd61440>25'd262144))) begin geom_error_latch<=1;geom_cfg_state<=0;end
    else begin poly_index<=0;geom_cfg_state<=5;end
   end else begin geom_start<=1;geom_cfg_state<=3;end
   3:geom_cfg_state<=4;
   4:if(!geom_bulk_busy) begin geom_done_latch<=geom_bulk_done;geom_error_latch<=geom_bulk_error;geom_cfg_state<=0;end
   5:begin 
    if({9'b0,poly_index}+16'd1=={11'b0,input_count}*16'd6) begin object_byte<=0;object_vertex<=0;geom_cfg_state<=scene_objects?24:sort_pass&&scene_mode?20:6;end else poly_index<=poly_index+1'b1;end
   6:begin poly_start<=1;geom_cfg_state<=7;end
   7:geom_cfg_state<=8;
   8:if(!poly_busy)begin if(poly_error||!poly_done)begin geom_error_latch<=1;geom_cfg_state<=0;end else if(poly_view)geom_cfg_state<=10;else begin poly_index<=0;geom_cfg_state<=9;end end
   10:begin view_start<=1;geom_cfg_state<=11;end
   11:geom_cfg_state<=12;
   12:if(!view_busy)begin if(view_error||!view_done)begin geom_error_latch<=1;geom_cfg_state<=0;end else begin poly_index<=0;gdc_index<=0;geom_cfg_state<=poly_gdc?13:9;end end
   13:if(gdc_index==list_len)begin
    if(scene_mode)begin scene_dst<=scene_dst+{16'b0,list_len};scene_src<=scene_src+face_stride;scene_left<=scene_left-1'b1;sort_scan<=0;sort_found<=0;geom_cfg_state<=scene_left==1?19:scene_sort?22:15;end
    else begin geom_done_latch<=1;geom_cfg_state<=0;end
   end else gdc_index<=gdc_index+1'b1;
   14:if(gdc_index==8)begin scene_dst<=scene_dst+24'd9;sort_scan<=0;sort_found<=0;geom_cfg_state<=scene_sort?22:15;end else gdc_index<=gdc_index+1'b1;
   15:begin if(mem[scene_src]<3||mem[scene_src]>16)begin geom_error_latch<=1;geom_cfg_state<=0;end else begin scene_n<=mem[scene_src];geom_cfg_state<=16;end end
   16:begin scene_color<=mem[scene_src+24'd1];poly_index<=0;sort_vertex<=0;geom_cfg_state<=5;end
   24:begin if(object_byte==23)geom_cfg_state<=25;else object_byte<=object_byte+1'b1;end
   25:geom_cfg_state<=26;
   26:if(!object_busy)begin
    if(object_error||!object_done)begin geom_error_latch<=1;geom_cfg_state<=0;end
    else begin if(object_vertex==scene_n-1)geom_cfg_state<=sort_pass?20:6;else begin object_vertex<=object_vertex+1'b1;geom_cfg_state<=25;end end
   end
   20:begin : active_sort_depth
     reg signed [15:0] sort_x,sort_y,sort_z,sort_mx,sort_my,sort_mz;
     reg signed [31:0] sort_px,sort_py,sort_pz;
     reg signed [39:0] sort_key,sort_next;
     sort_x=poly_vertices[sort_vertex*48+:16];
     sort_y=poly_vertices[sort_vertex*48+16+:16];
     sort_z=poly_vertices[sort_vertex*48+32+:16];
     sort_mx=geom_desc[96+:16];sort_my=geom_desc[144+:16];sort_mz=geom_desc[192+:16];
     sort_px=sort_x*sort_mx;sort_py=sort_y*sort_my;sort_pz=sort_z*sort_mz;
     sort_key={{8{sort_px[31]}},sort_px}+{{8{sort_py[31]}},sort_py}+{{8{sort_pz[31]}},sort_pz};
     sort_next=(sort_vertex==0||sort_key>sort_max)?sort_key:sort_max;
     sort_max<=sort_next;if(sort_vertex==scene_n-1)begin sort_depth[sort_face[7:0]]<=sort_next;geom_cfg_state<=21;end else sort_vertex<=sort_vertex+1'b1;end
   21:if(sort_face+9'd1==geom_desc[48+:16])begin sort_pass<=0;gdc_index<=0;geom_cfg_state<=14;end else begin sort_face<=sort_face+1'b1;scene_src<=scene_src+24'd98;geom_cfg_state<=15;end
   22:begin
    if(!sort_used[sort_scan[7:0]]&&(!sort_found||sort_depth[sort_scan[7:0]]>sort_best_depth))begin sort_found<=1;sort_best<=sort_scan[7:0];sort_best_depth<=sort_depth[sort_scan[7:0]];end
    if(sort_scan+9'd1==geom_desc[48+:16])geom_cfg_state<=23;else sort_scan<=sort_scan+1'b1;
   end
   23:begin sort_used[sort_best]<=1;scene_src<=geom_desc[0+:24]+({16'b0,sort_best}*face_stride);geom_cfg_state<=15;end
   19:begin if(scene_auto)geom_cfg_state<=28;else begin geom_done_latch<=1;geom_cfg_state<=0;end end
   28:if(auto_ready)geom_cfg_state<=29;
   29:if(auto_done||auto_error)begin geom_done_latch<=auto_done&&!auto_error;geom_error_latch<=auto_error;geom_cfg_state<=0;end
   9:if({1'b0,poly_index}==({3'b0,final_count}*8'd6))begin geom_done_latch<=1;geom_cfg_state<=0;end else poly_index<=poly_index+1'b1;
   default:;
  endcase
 end
end
`endif
endmodule
`endif
