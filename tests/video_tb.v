`timescale 1ns/1ps
module video_tb;
reg clk=0, reset=1, cs=0,we=0;
reg [7:0] a=0;
reg [7:0] d=0;
wire [7:0] q;
wire h,v,nmi,irq;
wire [31:0] rgb;
always #5 clk=~clk;
video_chip #(.PIXEL_DIV(4)) dut(.clk(clk),.reset(reset),.cs(cs),.reg_addr(a),.we(we),.din(d),.dout(q),.hsync(h),.vsync(v),.rgb(rgb),.nmi(nmi),.irq(irq),.irq_ack(1'b0),.dma_request(1'b0),.dma_we(1'b0),.dma_addr(18'b0),.dma_din(8'b0),.list_data(8'b0),.list_valid(1'b0),.list_error(1'b0),.auto_start(1'b0),.auto_addr(24'b0),.auto_length(16'b0),.auto_present(1'b0),.auto_page(2'b0));
task wr(input [7:0] r,input [7:0] b);
begin @(negedge clk);cs=1;we=1;a=r;d=b;@(posedge clk);#1;cs=0;we=0;end
endtask
task rd(input [7:0] r,input [7:0] expected);
begin @(negedge clk);cs=1;we=0;a=r;@(posedge clk);#1;
if(q!==expected) $fatal(1,"register %h expected %h got %h",r,expected,q);
cs=0;end
endtask
task ext(input [7:0] i,input [7:0] b);
begin wr(i,b);end
endtask
task ptr(input [17:0] p);
begin wr(8'hF0,p[7:0]);wr(8'hF1,p[15:8]);wr(8'hF2,{6'b0,p[17:16]});end
endtask
integer i;
wire [8:0] test_x,test_y;
wire test_h,test_v,test_on;
hvsync_generator #(.PIXEL_DIV(4),.H_DISPLAY(2),.H_BACK(1),.H_FRONT(1),.H_SYNC(1),.V_DISPLAY(2),.V_TOP(1),.V_BOTTOM(1),.V_SYNC(1)) timing(clk,reset,test_h,test_v,test_on,test_x,test_y);
integer cycle;
initial begin
 wait(reset==0);
 for(cycle=1;cycle<=100;cycle=cycle+1) begin
   @(posedge clk); #1;
   if(test_x !== ((cycle/4)%5) || test_y !== ((cycle/20)%5))
     $fatal(1,"pixel divider cycle %d x=%d y=%d",cycle,test_x,test_y);
 end
end
initial begin
repeat(3) @(negedge clk);reset=0;
rd(8'hFE,8'hFF);rd(8'hFF,8'h00);rd(8'h36,0);rd(8'hF4,1);rd(8'hF5,0);
ptr(18'h3ffff);wr(8'hF3,8'h42);rd(8'hF0,0);rd(8'hF1,0);rd(8'hF2,0);
ptr(18'h3ffff);rd(8'hF3,8'h42);
wr(8'hF4,0);ptr(18'h10000);wr(8'hF3,8'h12);rd(8'hF1,1);wr(8'hF4,1);
for(i=0;i<3;i=i+1) begin wr(8'hF5,i[7:0]);rd(8'hF5,i[7:0]);end
rd(8'h19,32);ext(8'h19,64);rd(8'h19,64);
ext(8'h15,17);rd(8'h15,17);
ext(8'h1b,120);rd(8'h1b,120);ext(8'h1c,8'h82);rd(8'h1c,8'h82);
ext(8'h25,1);rd(8'h1d,0);
ext(8'h2a,0);ext(8'h2b,8'h40);ext(8'h2c,1);
ext(8'h2d,2);ext(8'h2e,0);ext(8'h2f,2);ext(8'h30,0);
ext(8'h33,4);ext(8'h34,0);ext(8'h35,8'ha5);ext(8'h26,3);
repeat(20) @(negedge clk);rd(8'h26,0);
ptr(18'h14000);rd(8'hF3,8'ha5);rd(8'hF3,8'ha5);
ptr(18'h14004);rd(8'hF3,8'ha5);rd(8'hF3,8'ha5);
ext(8'h27,0);ext(8'h28,8'h40);ext(8'h29,1);
ext(8'h2a,8'h10);ext(8'h31,4);ext(8'h32,0);ext(8'h26,1);
repeat(20) @(negedge clk);rd(8'h26,0);
ptr(18'h14010);rd(8'hF3,8'ha5);rd(8'hF3,8'ha5);
ptr(18'h14014);rd(8'hF3,8'ha5);rd(8'hF3,8'ha5);
// GDC diagonal, reverse horizontal and clipped bottom.
wr(8'h37,2);wr(8'h38,3);wr(8'h39,5);wr(8'h3a,6);
wr(8'h3b,8'hc7);wr(8'h3c,0);wr(8'h3d,0);wr(8'h3e,2);
wr(8'h36,1);repeat(20) @(negedge clk);rd(8'h36,2);
ptr(18'h20302);rd(8'hF3,8'hc7);
ptr(18'h20403);rd(8'hF3,8'hc7);
ptr(18'h20504);rd(8'hF3,8'hc7);
ptr(18'h20605);rd(8'hF3,8'hc7);
wr(8'h37,5);wr(8'h38,8);wr(8'h39,2);wr(8'h3a,8);
wr(8'h36,1);repeat(20) @(negedge clk);rd(8'h36,2);
ptr(18'h20802);for(i=0;i<4;i=i+1) rd(8'hF3,8'hc7);
wr(8'hF6,1);wait(nmi===1'b1);@(negedge clk);rd(8'hF6,0);
$display("PASS video register and blitter tests");$finish;
end
initial begin #5000000;$fatal(1,"timeout");end
endmodule
