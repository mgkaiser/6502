`ifndef MGK_REU_H
`include "geometry_bulk.v"
`define MGK_REU_H
// Standalone DMA engine, synchronous memory bus. Grant must remain high
// for the entire transaction; arbiter must isolate CPU writes while granted.
module mgk_reu #(parameter A=18)(
 input clk,reset,cs,we,input [3:0] addr,input [7:0] din,
 output reg [7:0] dout,output busy,output reg event_irq,
 input grant,output [15:0] ram_addr,output [7:0] ram_din,
 input [7:0] ram_dout,output ram_we,output ram_request,
 output vram_request, vram_we, output [17:0] vram_addr,
 output [7:0] vram_din,input [7:0] vram_dout,input vram_grant,
 input geo_request,geo_write,input [23:0] geo_addr,input [7:0] geo_wdata,output reg [7:0] geo_rdata,output reg geo_ready,output reg geo_fault,
 input list_request,input [23:0] list_addr,output [7:0] list_data,output list_valid,list_error);
 reg [7:0] mem [0:(1<<A)-1];
 assign list_error=list_request && ({1'b0,list_addr}>=(25'd1<<A));
 reg list_ready;
 reg [7:0] list_byte;
 reg geo_wait;
 assign list_valid=list_ready && list_request && !list_error;
 assign list_data=list_byte;
 always @(posedge clk) begin
   if(reset) begin list_ready<=0;list_byte<=0;geo_wait<=0;geo_ready<=0;geo_fault<=0;geo_rdata<=0;end
   else begin
     geo_ready<=0;geo_fault<=0;
     if(!geo_request) geo_wait<=0;
     else if(!geo_wait && !busy) begin
       geo_wait<=1;
       if(({1'b0,geo_addr}>=(25'd1<<A))) geo_fault<=1;
       else begin
         if(geo_write) mem[geo_addr[A-1:0]]<=geo_wdata;
         else geo_rdata<=mem[geo_addr[A-1:0]];
         geo_ready<=1;
       end
     end
     if(list_ready) list_ready<=0;
     else if(list_request && !busy && !list_error) begin
       list_byte<=mem[list_addr[A-1:0]];
       list_ready<=1;
     end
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
 reg [2:0] geom_cfg_state;\n reg [17:0] geom_desc_ptr;\n reg [5:0] geom_desc_index;\n reg [255:0] geom_desc;\n reg geom_start,geom_done_latch,geom_error_latch;\n wire geom_bulk_busy,geom_bulk_done,geom_bulk_error;\n wire geom_mem_request,geom_mem_write;\n wire [23:0] geom_mem_addr;\n wire [7:0] geom_mem_wdata;\n wire [7:0] geom_mem_rdata=mem[geom_mem_addr[A-1:0]];\n wire geom_mem_fault=geom_mem_addr >= (24'd1<<A);\n assign busy=(state!=IDLE)||(geom_cfg_state!=0)||geom_bulk_busy;\n mgk_geometry_bulk #(.A(A)) geometry_bulk(.clk(clk),.reset(reset),.start(geom_start),\n  .source(geom_desc[0+:24]),.destination(geom_desc[24+:24]),.count(geom_desc[48+:16]),\n  .matrix(geom_desc[64+:144]),.translation(geom_desc[208+:48]),\n  .busy(geom_bulk_busy),.done(geom_bulk_done),.error(geom_bulk_error),.completed(),\n  .request(geom_mem_request),.write(geom_mem_write),.address(geom_mem_addr),.wdata(geom_mem_wdata),\n  .rdata(geom_mem_rdata),.ready(geom_mem_request),.fault(geom_mem_fault));
 assign ram_request=busy && operation<2;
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
    2:host_cfg[7:0]<=din;3:host_cfg[15:8]<=din;
    4:reu_cfg[7:0]<=din;5:reu_cfg[15:8]<=din;6:reu_cfg[23:16]<=din;
    7:len_cfg[7:0]<=din;8:len_cfg[15:8]<=din;
    9:vram_hi<=din[1:0];
    10:irq_enable<=din[0];11:fill_cfg<=din;
    default:;
   endcase
   if(geom_mem_request && geom_mem_write && !geom_mem_fault) mem[geom_mem_addr[A-1:0]]<=geom_mem_wdata;\n   if((operation<2 && grant) || operation==2 ||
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
always @(posedge clk) begin\n if(reset) begin geom_cfg_state<=0;geom_desc_ptr<=0;geom_desc_index<=0;geom_desc<=0;geom_start<=0;geom_done_latch<=0;geom_error_latch<=0;end\n else begin\n  geom_start<=0;\n  if(cs && we && !busy) case(addr)\n   13:geom_desc_ptr[7:0]<=din;\n   14:geom_desc_ptr[15:8]<=din;\n   15:begin geom_desc_ptr[17:16]<=din[1:0]; if(din[7]) begin geom_done_latch<=0;geom_error_latch<=0;geom_desc_index<=0; if(({1'b0,din[1:0],geom_desc_ptr[15:0]}+25'd32)>(25'd1<<A)) geom_error_latch<=1; else geom_cfg_state<=1; end end\n  endcase\n  case(geom_cfg_state)\n   1:begin geom_desc[geom_desc_index*8+:8]<=mem[(geom_desc_ptr+geom_desc_index)]; if(geom_desc_index==31) geom_cfg_state<=2; else geom_desc_index<=geom_desc_index+1'b1; end\n   2:begin geom_start<=1;geom_cfg_state<=3;end\n   3:geom_cfg_state<=4;\n   4:if(!geom_bulk_busy) begin geom_done_latch<=geom_bulk_done;geom_error_latch<=geom_bulk_error;geom_cfg_state<=0;end\n   default:;\n  endcase\n end\nend\nendmodule
`endif
