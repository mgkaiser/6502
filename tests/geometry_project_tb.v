`include "geometry_project.v"
module geometry_project_tb;
 reg clk=0;always #5 clk=~clk;
 reg reset=1,start=0;
 reg [47:0] vertex;
 reg [15:0] focal=16'd100,near_z=16'h0100,center_x=16'h0080,center_y=16'h0078;
 wire busy,done,error;wire [47:0] result;
 mgk_geometry_project dut(clk,reset,start,vertex,focal,near_z,center_x,center_y,busy,done,error,result);
 task run(input [47:0] v,input [47:0] expected,input fail);
 integer n;
 begin
  @(negedge clk);vertex=v;start=1;@(negedge clk);start=0;n=0;
  while(busy&&n<100)begin @(negedge clk);n=n+1;end
  if(busy||error!==fail||done!==!fail||(!fail&&result!==expected))
   $fatal(1,"projection v=%h result=%h expected=%h error=%b",v,result,expected,error);
 end endtask
 initial begin
  repeat(2)@(negedge clk);reset=0;
  // (x,y,z)=(1,0.5,2), focal=100, center=(128,120)
  run(48'h0200_0080_0100,48'h0200_0091_00b2,0);
  // Negative X and Y remain signed around the screen center.
  run(48'h0200_ff00_fe00,48'h0200_0046_001c,0);
  // Mixed signs and minimum signed coordinate exercise magnitude sizing.
  run(48'h0200_0100_ff00,48'h0200_00aa_004e,0);
  run(48'h0100_0000_8000,48'h0100_0078_ce80,0);
  // Near-plane and zero-depth rejection.
  run(48'h00ff_0000_0000,0,1);
  run(48'h0000_0000_0000,0,1);
  $display("GEOMETRY PROJECTION PASS");$finish;
 end
 initial begin #100000;$fatal(1,"projection timeout");end
endmodule
