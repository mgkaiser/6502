`include "geometry_polygon.v"
module geometry_polygon_tb;
 reg clk=0;always #5 clk=~clk;
 reg reset=1,start=0,cull=0;
 reg [767:0] vertices=0;
 reg [47:0] translation=0;
 reg [4:0] count=3;
 localparam [143:0] ID={16'h0100,16'h0000,16'h0000,16'h0000,16'h0100,16'h0000,16'h0000,16'h0000,16'h0100};
 wire busy,done,error;wire [4:0] out_count;wire [815:0] result;
 mgk_geometry_polygon dut(clk,reset,start,count,vertices,ID,translation,16'd100,16'h0100,16'd128,16'd120,cull,busy,done,error,out_count,result);
 task run(input [4:0] expected,input fail);
 integer cycles;
 begin @(negedge clk);start=1;@(negedge clk);start=0;cycles=0;
 while(busy&&cycles<5000)begin @(negedge clk);cycles=cycles+1;end
 if(busy||error!==fail||done!==!fail||(!fail&&out_count!==expected))$fatal(1,"polygon count=%d expected=%d error=%b",out_count,expected,error);
 end endtask
 initial begin
 repeat(2)@(negedge clk);reset=0;
 vertices[0+:48]=48'h0000_0000_0000;vertices[48+:48]=48'h0200_0000_0200;vertices[96+:48]=48'h0200_0200_0000;
 run(4,0);
 if(result[0+:48]!==48'h0100_00dc_0080||result[48+:48]!==48'h0100_0078_00e4||result[96+:48]!==48'h0200_0078_00e4||result[144+:48]!==48'h0200_00dc_0080)$fatal(1,"clipped projection %h",result[191:0]);
 translation=48'h0200_0000_0000;run(3,0);
 if(result[0+:48]!==48'h0200_0078_0080||result[48+:48]!==48'h0400_0078_00b2||result[96+:48]!==48'h0400_00aa_0080)$fatal(1,"translated projection");
 translation=48'hfd00_0000_0000;run(0,0);
 translation=48'h0200_0000_0000;cull=1;run(0,0);
 // Reverse winding: negative shoelace is front-facing.
 vertices[48+:48]=48'h0200_0200_0000;vertices[96+:48]=48'h0200_0000_0200;
 run(3,0);
 vertices[96+:48]=vertices[48+:48];run(0,0);
 cull=0;run(3,0);
 count=2;run(0,1);
 $display("GEOMETRY POLYGON PASS");$finish;
 end
 initial begin #200000;$fatal(1,"timeout");end
endmodule
