`timescale 1ns/1ps
`include "gdc.v"
module gdc_tb;
reg clk=0,reset=1,cs=0,we=0,grant=0;
reg [3:0] r=0;
reg [7:0] d=0;
wire [7:0] q,data;
wire req,irq;
wire [17:0] addr;
always #5 clk=~clk;
mgk_gdc dut(clk,reset,cs,we,r,d,q,req,grant,addr,data,,8'b0,irq,,,8'b0,1'b0,1'b0,1'b0,24'b0,16'b0,,,);
task wr(input [3:0] a,input [7:0] b);
begin @(negedge clk);cs=1;we=1;r=a;d=b;@(negedge clk);cs=0;we=0;end
endtask
integer n=0,events=0;
always @(posedge clk) begin
 if(irq) events=events+1;
 if(req && grant) begin
  if(addr!==18'h2ee02+n || data!==8'h55) $fatal(1,"unexpected pixel %h",addr);
  n=n+1;
 end
end
initial begin
 repeat(2) @(negedge clk);reset=0;
 wr(7,2);wr(8,238);wr(9,5);wr(10,238);wr(11,8'h55);
 wr(12,0);wr(13,0);wr(14,2);wr(15,1);wr(6,1);
 repeat(5) @(negedge clk);
 if(!req || n!=0) $fatal(1,"stall");
 wr(11,8'h99);wr(6,1);
 if(q!==5) $fatal(1,"busy rejection %h",q);
 grant=1;repeat(10) @(negedge clk);
 if(q!==6 || n!=4 || events!=1) $fatal(1,"completion");
 wr(6,6);wr(8,240);wr(10,255);wr(6,1);
 repeat(30) @(negedge clk);
 if(q!==2 || n!=4 || events!=2) $fatal(1,"clip");
 wr(14,3);wr(13,8'hff);wr(6,1);
 // Address validation occurs in SETUP, after the command write.
 repeat(2) @(negedge clk);
 if(q!==4 || events!=3 || n!=4) $fatal(1,"invalid surface status=%h events=%0d pixels=%0d",q,events,n);
 $display("PASS GDC stall, busy, latch, clipping, IRQ and bounds");$finish;
end
initial begin #100000;$fatal(1,"timeout");end
endmodule
