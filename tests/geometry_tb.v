`include "geometry_accel.v"
module geometry_tb;
 reg clk=0;always #5 clk=~clk;
 reg reset=1,start=0;
 reg [143:0] matrix;
 reg [47:0] vertex,translation;
 wire busy,done,error;
 wire [47:0] result;
 mgk_geometry_accel dut(clk,reset,start,matrix,vertex,translation,busy,done,error,result);
 task run(input [143:0] m,input [47:0] v,input [47:0] t,input [47:0] expected,input fail);
 integer n;
 begin
  @(negedge clk);matrix=m;vertex=v;translation=t;start=1;
  @(negedge clk);start=0;n=0;
  while(busy && n<20) begin @(negedge clk);n=n+1;end
  if(busy || error!==fail || done!==!fail || (!fail && result!==expected)) begin
   $display("MAC row=%d col=%d idx=%d a=%h b=%h product=%h total=%h shifted=%h m=%h v=%h t=%h",dut.row,dut.col,dut.idx,dut.a,dut.b,dut.product,dut.total,dut.shifted,dut.m,dut.v,dut.t);
   $fatal(1,"geometry result=%h expected=%h error=%b",result,expected,error);
  end
 end
 endtask
 localparam [143:0] ID={16'h0100,16'h0000,16'h0000,16'h0000,16'h0100,16'h0000,16'h0000,16'h0000,16'h0100};
 initial begin
  repeat(2) @(negedge clk);reset=0;
  run(ID,48'h0300_fe00_0100,0,48'h0300_fe00_0100,0);
  run(ID,48'h0300_fe00_0100,48'h0100_0200_ff00,48'h0400_0000_0000,0);
  run({16'h0100,16'h0000,16'h0000,16'h0000,16'h0000,16'hff00,16'h0000,16'h0100,16'h0000},48'h0300_0200_0100,0,48'h0300_0100_fe00,0);
  run(ID,48'h0000_0000_7fff,48'h0000_0000_0001,0,1);
  run(ID,48'h0000_0000_8000,48'h0000_0000_ffff,0,1);
  run(ID,48'h0000_0000_8000,0,48'h0000_0000_8000,0);
  $display("geometry regression passed");$finish;
 end
endmodule
