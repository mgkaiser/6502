`ifndef MGK_GEOMETRY_BULK_H
`define MGK_GEOMETRY_BULK_H
`include "geometry_accel.v"
`include "geometry_project.v"
// Byte bus: hold request/address/data until ready or fault.
// Source and destination must be identical or disjoint.
module mgk_geometry_bulk #(parameter A=18)(
 input clk,reset,start,input [23:0] source,destination,
 input [15:0] count,input [143:0] matrix,input [47:0] translation,
 output reg busy,done,error,output reg [15:0] completed,
 output request,write,output [23:0] address,output [7:0] wdata,
 input [7:0] rdata,input ready,fault,
 input project_enable,input [15:0] focal,near_z,center_x,center_y
);
 localparam READ=0,READ_GAP=1,LAUNCH=2,WAIT_MAC=3,WRITE=4,WRITE_GAP=5,PROJECT=6,WAIT_PROJECT=7;
 reg [2:0] state;
 reg [23:0] src,dst;
 reg [15:0] remaining;
 reg [2:0] byte_index;
 reg read_last,write_last;
 reg [47:0] vertex,t;
 reg [143:0] m;
 wire mac_busy,mac_done,mac_error;
 wire [47:0] result,projected;
 reg project_mode;
 reg [15:0] f,n,cx,cy;
 wire project_busy,project_done,project_error;
 wire [47:0] output_vertex=project_mode?projected:result;
 mgk_geometry_project projector(clk,reset,busy && state==PROJECT,result,f,n,cx,cy,project_busy,project_done,project_error,projected);
 wire [24:0] bytes={9'b0,count}*25'd6;
 wire [24:0] src_end={1'b0,source}+bytes;
 wire [24:0] dst_end={1'b0,destination}+bytes;
 mgk_geometry_accel mac(clk,reset,busy && state==LAUNCH,m,vertex,t,mac_busy,mac_done,mac_error,result);
 assign request=busy && (state==READ || state==WRITE);
 assign write=state==WRITE;
 assign address=request?((write?dst:src)+{21'b0,byte_index}):24'd0;
 assign wdata=output_vertex[byte_index*8+:8];
 always @(posedge clk) begin
  if(reset) begin busy<=0;done<=0;error<=0;completed<=0;state<=READ;src<=0;dst<=0;remaining<=0;byte_index<=0;read_last<=0;write_last<=0;vertex<=0;t<=0;m<=0;project_mode<=0;f<=0;n<=0;cx<=0;cy<=0;end
  else if(!busy && start) begin
   done<=0;error<=0;completed<=0;
   if(count==0) done<=1;
   else if(src_end>(25'd1<<A) || dst_end>(25'd1<<A) ||
     (source!=destination && {1'b0,source}<dst_end && {1'b0,destination}<src_end)) error<=1;
   else begin busy<=1;src<=source;dst<=destination;remaining<=count;byte_index<=0;m<=matrix;t<=translation;project_mode<=project_enable;f<=focal;n<=near_z;cx<=center_x;cy<=center_y;state<=READ;end
  end else if(busy) begin
   if(request && fault) begin busy<=0;error<=1;end
   else case(state)
    READ:if(ready) begin
     vertex[byte_index*8+:8]<=rdata;state<=READ_GAP;
     if(byte_index==5) begin byte_index<=0;read_last<=1;end
     else begin byte_index<=byte_index+1'b1;read_last<=0;end
    end
    READ_GAP:begin if(read_last) begin read_last<=0;state<=LAUNCH;end else state<=READ;end
    LAUNCH:state<=WAIT_MAC;
    WAIT_MAC:if(mac_error) begin busy<=0;error<=1;end
     else if(mac_done) state<=project_mode?PROJECT:WRITE;
    PROJECT:state<=WAIT_PROJECT;
    WAIT_PROJECT:if(project_error) begin busy<=0;error<=1;end else if(project_done) state<=WRITE;
    WRITE:if(ready) begin
     state<=WRITE_GAP;
     if(byte_index==5) begin
      write_last<=1;completed<=completed+1'b1;byte_index<=0;
      if(remaining==1) begin busy<=0;done<=1;end
      else begin remaining<=remaining-1'b1;src<=src+24'd6;dst<=dst+24'd6;end
     end else begin byte_index<=byte_index+1'b1;write_last<=0;end
    end
    WRITE_GAP:begin if(write_last) begin write_last<=0;state<=READ;end else state<=WRITE;end
   endcase
  end
 end
endmodule
`endif
