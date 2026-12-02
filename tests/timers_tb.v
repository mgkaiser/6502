`timescale 1ns/1ps
`include "timers.v"
`include "irq_controller.v"
module timers_tb;
reg clk=0,reset=1,cs=0,we=0,ics=0,iwe=0;
reg [3:0] addr=0,ia=0;
reg [7:0] din=0,id=0;
wire [7:0] dout,iod;
wire [3:0] events;
wire irq;
integer hits[0:3],i,j;
mgk_timers dut(clk,reset,cs,we,addr,din,dout,events);
irq_controller ic(.clk(clk),.reset(reset),.cs(ics),.we(iwe),.addr(ia),.din(id),.sources({19'b0,events,9'b0}),.dout(iod),.irq(irq));
always #5 clk=~clk;
always @(posedge clk) if(!reset) for(integer k=0;k<4;k=k+1) if(events[k]) hits[k]=hits[k]+1;
task wr(input [3:0] a,input [7:0] d);
begin @(negedge clk);cs=1;we=1;addr=a;din=d;@(negedge clk);cs=0;we=0;end endtask
task iw(input [3:0] a,input [7:0] d);
begin @(negedge clk);ics=1;iwe=1;ia=a;id=d;@(negedge clk);ics=0;iwe=0;end endtask
task ir(input [3:0] a,input [7:0] d);
begin ia=a;#1;if(iod!==d)$fatal(1,"IRQ register %h expected %h got %h",a,d,iod);end endtask
initial begin
for(i=0;i<4;i=i+1) hits[i]=0;
repeat(2) @(negedge clk);reset=0;
for(i=0;i<4;i=i+1) begin
wr(i*4,3+i);wr(i*4+1,0);wr(i*4+2,1);
repeat(20) @(negedge clk);
for(j=0;j<4;j=j+1) if(hits[j]!=(j<=i?1:0)) $fatal(1,"one-shot timer %0d expected %0d got %0d",j,j<=i?1:0,hits[j]);
end
ir(1,8'h1e);if(irq)$fatal(1,"masked IRQ asserted");
iw(5,8'h1e);iw(13,1);
for(i=0;i<4;i=i+1) begin ir(12,9+i);if(!irq)$fatal(1,"missing IRQ %0d",i);iw(9,2<<i);end
ir(12,255);if(irq)$fatal(1,"IRQ stuck");
wr(0,3);wr(2,3);repeat(20) @(negedge clk);
if(hits[0]!=6)$fatal(1,"periodic expected 6 got %0d",hits[0]);
wr(2,0);j=hits[0];repeat(20) @(negedge clk);
if(hits[0]!=j)$fatal(1,"disabled timer fired");
$display("PASS four timers and IRQ routing");$finish;
end
initial begin #100000;$fatal(1,"timer test timeout");end
endmodule
