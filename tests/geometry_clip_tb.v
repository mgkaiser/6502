`include "geometry_clip.v"
module geometry_clip_tb;
 reg clk=0;always #5 clk=~clk;
 reg reset=1,start=0;reg [4:0] count=3;reg [767:0] vertices=0;reg [15:0] near_z=256;
 wire busy,done,error;wire [4:0] out_count;wire [815:0] result;
 mgk_geometry_clip dut(clk,reset,start,count,vertices,near_z,busy,done,error,out_count,result);
 task run(input [4:0] expected,input fail);
 integer cycles;
 begin @(negedge clk);start=1;@(negedge clk);start=0;cycles=0;
 while(busy&&cycles<3000)begin @(negedge clk);cycles=cycles+1;end
 if(busy||error!==fail||done!==!fail||(!fail&&out_count!==expected))$fatal(1,"clip count=%d expected=%d error=%b",out_count,expected,error);
 end endtask
 initial begin
 repeat(2)@(negedge clk);reset=0;
 vertices[0+:48]=48'h0200_0000_0000;vertices[48+:48]=48'h0200_0000_0200;vertices[96+:48]=48'h0200_0200_0000;
 run(3,0);if(result[143:0]!==vertices[143:0])$fatal(1,"inside");
 vertices[32+:16]=0;run(4,0);
 if(result[0+:48]!==48'h0100_0100_0000||result[48+:48]!==48'h0100_0000_0100||result[96+:48]!==vertices[48+:48]||result[144+:48]!==vertices[96+:48])$fatal(1,"crossing %h",result[191:0]);
 vertices[0+:48]=48'h0000_0000_fe00;vertices[48+:48]=48'h0200_0000_0000;vertices[96+:48]=48'h0200_fe00_fe00;
 run(4,0);if(result[0+:48]!==48'h0100_ff00_fe00||result[48+:48]!==48'h0100_0000_ff00)$fatal(1,"negative intersection");
 vertices[32+:16]=256;run(3,0);if(result[143:0]!==vertices[143:0])$fatal(1,"on plane");
 vertices[32+:16]=0;vertices[80+:16]=0;vertices[128+:16]=0;run(0,0);
 count=2;run(0,1);
 $display("GEOMETRY CLIP PASS");$finish;
 end
 initial begin #100000;$fatal(1,"timeout");end
endmodule
