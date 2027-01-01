`timescale 1ns/1ps
`include "gdc.v"
module gdc_list_tb;
reg clk=0,reset=1,cs=0,we=0;
reg [3:0] r=0;reg [7:0] d=0;
wire [7:0] q,data;wire req,irq,lr;
wire [17:0] addr;wire [23:0] la;
reg [7:0] mem[0:63];reg [7:0] pixels[0:65535];
always #5 clk=~clk;
mgk_gdc dut(clk,reset,cs,we,r,d,q,req,1'b1,addr,data,,8'b0,irq,lr,la,mem[la[5:0]],lr,1'b0,1'b0,24'b0,16'b0,,,);
always @(posedge clk) if(req) pixels[addr[15:0]]<=data;
task wr(input [3:0] a,input [7:0] b);
begin @(negedge clk);cs=1;we=1;r=a;d=b;@(negedge clk);cs=0;we=0;end
endtask
integer i,xx,yy;
reg [7:0] expected;
task run_list(input [7:0] n);
begin wr(10,n);wr(6,25);wait(q==2);@(negedge clk);end
endtask
task clear_pixels;
begin for(i=0;i<65536;i=i+1)pixels[i]=0;end
endtask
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
// Check every pixel of the first triangle, including its diagonal.
for(yy=10;yy<=20;yy=yy+1) for(xx=10;xx<=20;xx=xx+1) begin
 expected=(xx+yy<30)?99:0;
 if(pixels[yy*256+xx]!==expected) $fatal(1,"triangle %d,%d",xx,yy);
end
// Two triangles partition a 10x10 square, with no gaps or overlap.
clear_pixels;
mem[0]=5;mem[1]=3;mem[2]=0;mem[3]=0;mem[4]=0;mem[5]=11;mem[6]=0;mem[7]=0;mem[8]=1;
mem[9]=10;mem[10]=10;mem[11]=20;mem[12]=10;mem[13]=10;mem[14]=20;mem[15]=255;
run_list(16);
mem[5]=22;mem[9]=20;mem[10]=20;
run_list(16);
for(yy=9;yy<=21;yy=yy+1) for(xx=9;xx<=21;xx=xx+1) begin
 expected=0;
 if(xx>=10 && xx<20 && yy>=10 && yy<20) expected=(xx+yy<30)?11:22;
 if(pixels[yy*256+xx]!==expected) $fatal(1,"shared edge %d,%d",xx,yy);
end
// Concave L, bottom clipped at y=240.
clear_pixels;
mem[1]=6;mem[5]=33;
mem[9]=10;mem[10]=230;mem[11]=20;mem[12]=230;
mem[13]=20;mem[14]=235;mem[15]=15;mem[16]=235;
mem[17]=15;mem[18]=245;mem[19]=10;mem[20]=245;mem[21]=255;
run_list(22);
for(yy=229;yy<=246;yy=yy+1) for(xx=9;xx<=21;xx=xx+1) begin
 expected=0;
 if(yy>=230 && yy<240 && xx>=10 && (xx<15 || (xx<20 && yy<235))) expected=33;
 if(pixels[yy*256+xx]!==expected) $fatal(1,"concave/clipped %d,%d",xx,yy);
end
$display("PASS GDC rectangle, triangle, shared edge, concave and clipping");$finish;
end
initial begin #2000000;$fatal(1,"timeout");end
endmodule
