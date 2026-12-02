`timescale 1ns/1ps
`include "irq_controller.v"
module irq_tb;
reg clk=0,reset=1,cs=0,we=0;
reg [3:0] addr=0;
reg [7:0] din=0;
reg [31:0] sources=0;
wire [7:0] dout;
wire irq;
irq_controller dut(clk,reset,cs,we,addr,din,sources,dout,irq);
always #5 clk=~clk;
task wr(input [3:0] a,input [7:0] d);
begin @(negedge clk);cs=1;we=1;addr=a;din=d;@(negedge clk);cs=0;we=0;end endtask
task rd(input [3:0] a,input [7:0] d);
begin addr=a;#1;if(dout!==d)$fatal(1,"IRQ reg %h expected %h got %h",a,d,dout);end endtask
initial begin
@(negedge clk);reset=0;sources=32'h80000003;
@(negedge clk);sources=0;
rd(0,3);rd(3,128);rd(12,255);
wr(4,3);wr(7,128);rd(12,0);
if(irq)$fatal(1,"global mask");
wr(13,1);if(!irq)$fatal(1,"IRQ missing");
wr(8,1);rd(12,1);
wr(8,2);rd(12,31);
wr(11,128);rd(12,255);
if(irq)$fatal(1,"IRQ stuck");
@(negedge clk);sources=1;cs=1;we=1;addr=8;din=1;
@(negedge clk);sources=0;cs=0;we=0;rd(0,1);
wr(8,1);rd(0,0);
$display("PASS IRQ controller");$finish;
end
endmodule
