`include "reu.v"
module reu_tb;
 reg clk=0;always #5 clk=~clk;
 reg reset=1,cs=0,we=0,grant=0;
 reg [3:0] addr=0;reg [7:0] din=0;
 wire [7:0] dout,ram_din;wire busy,event_irq,ram_we,ram_request;
 wire [15:0] ram_addr;
 reg [7:0] ram[0:65535];reg [7:0] ram_dout;
 wire vr_req,vr_we;
 wire [17:0] vr_addr;
 wire [7:0] vr_din;
 reg [7:0] vr_dout;
 reg [7:0] video_mem[0:262143];
 reg allow_video=0;
 wire vr_grant=vr_req && allow_video;
 integer i,hits=0;
 always @(posedge clk) if(vr_grant)begin
  if(vr_we)video_mem[vr_addr]<=vr_din;
  else vr_dout<=video_mem[vr_addr];
 end
 mgk_reu #(.A(18)) dut(clk,reset,cs,we,addr,din,dout,busy,event_irq,grant,ram_addr,ram_din,ram_dout,ram_we,ram_request,vr_req,vr_we,vr_addr,vr_din,vr_dout,vr_grant,1'b0,24'b0,,,);
 always @(posedge clk)begin
  ram_dout<=ram[ram_addr];if(ram_we)ram[ram_addr]<=ram_din;
  if(event_irq)hits<=hits+1;
 end
 task wr(input [3:0] a,input [7:0] d);begin
  @(negedge clk);cs=1;we=1;addr=a;din=d;
  @(negedge clk);cs=0;we=0;
 end endtask
 task status(input [7:0] expected);begin
  @(negedge clk);addr=0;#1;if(dout!==expected)$fatal(1,"status %h expected %h",dout,expected);
 end endtask
 task finish_dma;begin
  grant=1;wait(!busy);repeat(2)@(negedge clk);grant=0;status(2);
 end endtask
 initial begin
  repeat(2)@(negedge clk);reset=0;
  for(i=0;i<16;i=i+1)ram[16'h1000+i]=i^8'ha5;
  wr(2,0);wr(3,8'h10);wr(4,8'hf8);wr(5,8'hff);wr(6,1);
  wr(7,16);wr(8,0);wr(10,1);wr(1,8'h80);
  status(1);if(!ram_request)$fatal(1,"missing RAM request");repeat(5)@(negedge clk);status(1);
  finish_dma;
  wr(3,8'h20);wr(1,8'h81);finish_dma;
  for(i=0;i<16;i=i+1)if(ram[16'h2000+i] !== (8'ha5 ^ i[7:0]))$fatal(1,"round trip %d",i);
  wr(11,8'h5a);wr(1,8'h82);
  status(1);
  while(busy)begin
   if(ram_request || ram_we || grant)$fatal(1,"fill claims main RAM");
   @(negedge clk);
  end
  status(2);
  wr(1,8'h81);finish_dma;
  for(i=0;i<16;i=i+1)if(ram[16'h2000+i]!==8'h5a)$fatal(1,"fill %d",i);
  wr(3,8'hbf);wr(1,8'h81);status(4);
  wr(3,8'h20);wr(6,4);wr(1,8'h80);status(4);
  wr(0,4);status(0);
  if(hits!=6)$fatal(1,"IRQ count %d",hits);
  wr(6,0);wr(4,0);wr(5,0);wr(2,8'hf8);wr(3,8'hff);wr(9,1);
  for(i=0;i<16;i=i+1)video_mem[18'h1fff8+i]=i^8'hc3;
  wr(1,8'h83);status(1);
  repeat(5)@(negedge clk);
  if(!busy || ram_request || !vr_req)$fatal(1,"VRAM read wait");
  allow_video=1;wait(!busy);status(2);
  wr(2,0);wr(3,0);wr(9,3);wr(1,8'h84);
  wait(!busy);status(2);
  for(i=0;i<16;i=i+1)if(video_mem[18'h30000+i] !== (8'hc3 ^ i[7:0]))$fatal(1,"VRAM round trip %d",i);
  wr(2,8'hff);wr(3,8'hff);wr(1,8'h84);status(4);
  $display("REU PASS");$finish;
 end
 initial begin #100000;$fatal(1,"timeout");end
endmodule
