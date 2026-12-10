`include "viewport_clip.v"
module viewport_clip_tb;
 reg clk=0;always #5 clk=~clk;
 reg reset=1,start=0;reg [4:0] count=4;reg [815:0] vertices=0;
 wire busy,done,error;wire [4:0] out_count;wire [1007:0] result;
 mgk_viewport_clip dut(clk,reset,start,count,vertices,busy,done,error,out_count,result);
 integer i;
 task run(input [4:0] expected);
 begin @(negedge clk);start=1;@(negedge clk);start=0;wait(!busy);@(negedge clk);
 if(error||!done||out_count!==expected)$fatal(1,"viewport count %d expected %d",out_count,expected);
 for(i=0;i<out_count;i=i+1)if($signed(result[i*48+:16])<0||result[i*48+:16]>255||$signed(result[i*48+16+:16])<0||result[i*48+16+:16]>239)$fatal(1,"outside");
 end endtask
 initial begin
 repeat(2)@(negedge clk);reset=0;
 vertices[0+:48]=48'h0200_fff6_fff6;vertices[48+:48]=48'h0200_fff6_012c;vertices[96+:48]=48'h0200_012c_012c;vertices[144+:48]=48'h0200_012c_fff6;
 run(4);
 if(result[0+:48]!==48'h0200_00ef_0000||result[48+:48]!==48'h0200_0000_0000||result[96+:48]!==48'h0200_0000_00ff||result[144+:48]!==48'h0200_00ef_00ff)$fatal(1,"rectangle %h",result[191:0]);
 vertices[0+:48]=48'h0200_000a_fff6;vertices[48+:48]=48'h0200_000a_fff0;vertices[96+:48]=48'h0200_0014_fff0;vertices[144+:48]=48'h0200_0014_fff6;run(0);
 vertices[0+:48]=48'h0200_000a_000a;vertices[48+:48]=48'h0200_000a_0014;vertices[96+:48]=48'h0200_0014_0014;vertices[144+:48]=48'h0200_0014_000a;run(4);
 if(result[191:0]!==vertices[191:0])$fatal(1,"inside");
 $display("VIEWPORT CLIP PASS");$finish;
 end
 initial begin #200000;$fatal(1,"timeout");end
endmodule
