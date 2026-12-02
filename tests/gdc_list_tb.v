`timescale 1ns/1ps
`include "gdc.v"
module gdc_list_tb;
reg clk=0,reset=1,cs=0,we=0;
reg [3:0] r=0;reg [7:0] d=0;
wire [7:0] q,data;wire req,irq,lr;
wire [17:0] addr;wire [23:0] la;
reg [7:0] mem[0:63];reg [7:0] pixels[0:65535];
always #5 clk=~clk;
mgk_gdc dut(clk,reset,cs,we,r,d,q,req,1'b1,addr,data,irq,lr,la,mem[la[5:0]],lr,1'b0);
always @(posedge clk) if(req) pixels[addr[15:0]]<=data;
task wr(input [3:0] a,input [7:0] b);
begin @(negedge clk);cs=1;we=1;r=a;d=b;@(negedge clk);cs=0;we=0;end
endtask
integer i;
initial begin
for(i=0;i<65536;i=i+1)pixels[i]=0;
mem[0]=2;mem[1]=2;mem[2]=3;mem[3]=4;mem[4]=5;mem[5]=77;mem[6]=0;mem[7]=0;mem[8]=1;
mem[9]=5;mem[10]=3;mem[11]=0;mem[12]=0;mem[13]=0;mem[14]=99;mem[15]=0;mem[16]=0;mem[17]=1;
mem[18]=10;mem[19]=10;mem[20]=20;mem[21]=10;mem[22]=10;mem[23]=20;mem[24]=255;
repeat(2) @(negedge clk);reset=0;
wr(7,0);wr(8,0);wr(9,0);wr(10,25);wr(11,0);wr(6,25);
wait(q==2);@(negedge clk);
if(pixels[16'h0302]!=77 || pixels[16'h0504]!=77 || pixels[16'h0403]!=77 || pixels[16'h0604]!=0) $fatal(1,"rectangle");
if(pixels[16'h0c0c]!=99 || pixels[16'h1414]!=0 || pixels[16'h0a0a]!=99) $fatal(1,"polygon");
$display("PASS GDC list rectangle and polygon");$finish;
end
initial begin #10000000;$fatal(1,"timeout");end
endmodule
