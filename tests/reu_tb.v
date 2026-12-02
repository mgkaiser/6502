`include "reu.v"
module reu_tb;
 reg clk=0;always #5 clk=~clk;
 reg reset=1,cs=0,we=0,grant=0;
 reg [3:0] addr=0;reg [7:0] din=0;
 wire [7:0] dout,ram_din;wire busy,event_irq,ram_we,ram_request;
 wire [15:0] ram_addr;
 reg [7:0] ram[0:65535];reg [7:0] ram_dout;
 integer i,hits=0;
 mgk_reu #(.A(18)) dut(clk,reset,cs,we,addr,din,dout,busy,event_irq,grant,ram_addr,ram_din,ram_dout,ram_we,ram_request);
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
  $display("REU PASS");$finish;
 end
 initial begin #100000;$fatal(1,"timeout");end
endmodule
