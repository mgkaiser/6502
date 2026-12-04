`timescale 1ns/1ps
`include "cpu_speed.v"
module cpu_speed_tb;
reg clk=0,reset=1,wr=0;
reg [7:0] din=0;
wire [7:0] speed;
wire tick;
always #5 clk=~clk;
mgk_cpu_speed #(.SYSTEM_HZ(10000000)) dut(clk,reset,wr,din,speed,tick);
task check(input [7:0] rate);
integer i,n;
begin
 @(negedge clk);#1;din=rate;wr=1;
 @(negedge clk);#1;wr=0;
 if(speed!==rate) $fatal(1,"speed readback");
 n=0;
 for(i=0;i<100;i=i+1) begin @(posedge clk);if(tick)n=n+1;end
 if(n!=rate*10) $fatal(1,"rate %d ticks %d",rate,n);
end
endtask
initial begin
 repeat(3) @(negedge clk);#1;reset=0;
 if(speed!==8) $fatal(1,"reset speed");
 check(1);check(2);check(4);check(8);
 @(negedge clk);#1;din=3;wr=1;
 @(negedge clk);#1;wr=0;
 if(speed!==8) $fatal(1,"invalid speed accepted");
 $display("PASS CPU speed");$finish;
end
endmodule
