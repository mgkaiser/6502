`timescale 1ns/1ps
`include "video_chip_fpga.v"
`include "video_chip.v"
// Write the same public video registers to the BRAM-oriented FPGA renderer
// and functional RTL renderer. Compare presented pixels, not private arrays.
module affine_scanout_tb;
 reg clk=0,fast_clk=0,reset=1,cs=0,we=0;
 always #20 clk=~clk;
 always #5 fast_clk=~fast_clk;
 reg [7:0] ra=0,di=0;
 wire [7:0] qf,qr;
 wire [31:0] rgbf,rgbr;
 wire cif,cir,dgf,dgr;
 reg dreq=0,dwe=0;
 reg [17:0] da=0;
 reg [7:0] dd=0;
 wire gf,gr;
 video_chip_fpga #(.PIXEL_DIV(4)) fpga(
   .clk(clk),.fast_clk(fast_clk),.reset(reset),.cs(cs),.reg_addr(ra),.we(we),.din(di),.dout(qf),
   .hsync(),.vsync(),.rgb(rgbf),.nmi(),.irq(),.irq_ack(1'b0),.vblank_event(),.raster_event(),.collision_event(cif),
   .dma_request(dreq),.dma_we(dwe),.dma_addr(da),.dma_din(dd),.dma_dout(),.dma_grant(gf),
   .gdc_event(dgf),.list_request(),.list_addr(),.list_data(8'b0),.list_valid(1'b0),.list_error(1'b0),
   .auto_start(1'b0),.auto_addr(24'b0),.auto_length(16'b0),.auto_ready(),.auto_done(),.auto_error(),.auto_present(1'b0),.auto_page(2'b0));
 video_chip #(.PIXEL_DIV(4)) refvideo(
   .clk(clk),.reset(reset),.cs(cs),.reg_addr(ra),.we(we),.din(di),.dout(qr),
   .hsync(),.vsync(),.rgb(rgbr),.nmi(),.irq(),.irq_ack(1'b0),.vblank_event(),.raster_event(),.collision_event(cir),
   .dma_request(dreq),.dma_we(dwe),.dma_addr(da),.dma_din(dd),.dma_dout(),.dma_grant(gr),
   .gdc_event(dgr),.list_request(),.list_addr(),.list_data(8'b0),.list_valid(1'b0),.list_error(1'b0),
   .auto_start(1'b0),.auto_addr(24'b0),.auto_length(16'b0),.auto_ready(),.auto_done(),.auto_error(),.auto_present(1'b0),.auto_page(2'b0));
 task vw(input [7:0] a,input [7:0] b);
   begin @(negedge clk);cs=1;we=1;ra=a;di=b;@(negedge clk);cs=0;we=0;end
 endtask
 task checkreg(input [7:0] a,input [7:0] value);
   begin @(negedge clk);ra=a;#1;
     if(qf!==value||qr!==value)$fatal(1,"register %h expected %h FPGA %h reference %h",a,value,qf,qr);
   end
 endtask
 task base(input [7:0] r,input [17:0] a);
   begin vw(r,a[7:0]);vw(r+1,a[15:8]);vw(r+2,{6'b0,a[17:16]});end
 endtask
 task ptr(input [17:0] a);
   begin base(8'hf0,a);end
 endtask
 task put(input [17:0] a,input [7:0] b);
   begin ptr(a);vw(8'hf3,b);end
 endtask
 task get(input [7:0] expected);
   begin @(negedge clk);cs=1;we=0;ra=8'hf3;@(posedge clk);#1;
     if(qf!==expected||qr!==expected)$fatal(1,"VRAM read expected %h FPGA %h reference %h",expected,qf,qr);
     @(negedge clk);cs=0;
   end
 endtask
 task blit_dims(input [17:0] src,dst,input [15:0] w,h,ss,ds);
   begin base(8'h27,src);base(8'h2a,dst);
     vw(8'h2d,w[7:0]);vw(8'h2e,w[15:8]);vw(8'h2f,h[7:0]);vw(8'h30,h[15:8]);
     vw(8'h31,ss[7:0]);vw(8'h32,ss[15:8]);vw(8'h33,ds[7:0]);vw(8'h34,ds[15:8]);
   end
 endtask
 task idle;
   begin @(negedge clk);ra=8'h26;#1;wait(qf[0]===1'b0 && qr[0]===1'b0);@(negedge clk);end
 endtask
 task fill(input [17:0] dst,input [15:0] w,h,ds,input [7:0] b);
   begin blit_dims(0,dst,w,h,0,ds);vw(8'h35,b);vw(8'h26,3);idle;end
 endtask
 task scroll(input [10:0] sx,sy);
   begin vw(8'h15,sx[7:0]);vw(8'h16,{5'b0,sx[10:8]});vw(8'h17,sy[7:0]);vw(8'h18,{5'b0,sy[10:8]});end
 endtask
 task sprite(input [5:0] n,input [7:0] sx,sy,input [17:0] image,input [7:0] flags,c1,c2,c3);
   begin ptr(18'h3f900+{8'b0,n,4'b0});vw(8'hf3,sx);vw(8'hf3,sy);
     vw(8'hf3,image[7:0]);vw(8'hf3,image[15:8]);vw(8'hf3,{6'b0,image[17:16]});
     vw(8'hf3,flags);vw(8'hf3,c1);vw(8'hf3,c2);vw(8'hf3,c3);end
 endtask
 reg [31:0] captured[0:255];
 function [31:0] color(input [7:0] c);
   color={8'hff,c,c,c};
 endfunction
 integer x;
 task line(input [8:0] y);
   begin
     if(fpga.vpos>=y)$fatal(1,"test missed target line %0d (current %0d)",y,fpga.vpos);
     wait(fpga.vpos==y && fpga.hpos==0);
     for(x=0;x<256;x=x+1)begin
       wait(fpga.hpos==x);
       @(negedge clk);
       if(fpga.vpos!==y||refvideo.vpos!==y||fpga.hpos!==x||refvideo.hpos!==x)
         $fatal(1,"raster alignment x=%0d y=%0d",x,y);
       if(rgbf!==rgbr||$isunknown(rgbf))$fatal(1,"FPGA pixel (%0d,%0d) FPGA=%h reference=%h",x,y,rgbf,rgbr);
       captured[x]=rgbf;
     end
     $display("PASS FPGA line %0d: 256 RGB pixels equal native RTL",y);
   end
 endtask
 task pixel(input integer xx,input [7:0] expected);
   begin if(captured[xx]!==color(expected))$fatal(1,"pixel %0d expected index %0d RGB %h",xx,expected,captured[xx]);end
 endtask

 integer i,y;
 task row(input integer ry,input [31:0] u,v,du,dv);
   integer j;
   begin ptr(18'h20000+16*ry);
     for(j=0;j<4;j=j+1)vw(8'hf3,u>>(8*j));
     for(j=0;j<4;j=j+1)vw(8'hf3,v>>(8*j));
     for(j=0;j<4;j=j+1)vw(8'hf3,du>>(8*j));
     for(j=0;j<4;j=j+1)vw(8'hf3,dv>>(8*j));
   end
 endtask
 initial begin
   repeat(10) @(negedge clk);reset=0;
   vw(8'hf4,1);ptr(18'h3fd00);
   for(i=0;i<32;i=i+1)begin vw(8'hf3,i);vw(8'hf3,i);vw(8'hf3,i);end
   ptr(18'h30000);for(y=0;y<4;y=y+1)for(i=0;i<7;i=i+1)vw(8'hf3,i<4?4*y+i:0);
   fill(18'h20000,16,240,16,0);fill(18'h10200,256,1,256,9);
   row(4,32'hffffc000,65536,32768,0);
   row(5,3*65536,6*65536,32'hffff0000,0);
   base(8'h00,18'h10000);vw(8'hf5,0);
   vw(8'h4b,13);vw(8'h4c,7);vw(8'h4d,20);base(8'h4e,18'h30000);
   vw(8'h51,4);vw(8'h52,0);vw(8'h53,4);vw(8'h54,0);vw(8'h55,7);vw(8'h56,0);
   base(8'h57,18'h20000);vw(8'h4a,1);checkreg(8'h4a,2);
   vw(8'h4c,99);checkreg(8'h4a,6);checkreg(8'h4c,7);
   wait(fpga.vpos==240);repeat(6) @(negedge clk);checkreg(8'h4a,5);
   vw(8'h4a,4);checkreg(8'h4a,1);
   vw(8'h1b,4);vw(8'h1c,131);
   ptr(18'h18000);for(i=0;i<8;i=i+1)vw(8'hf3,255);
   sprite(0,0,4,18'h18000,65,31,0,0);
   wait(fpga.vpos==0);line(2);pixel(0,9);
   line(4);
   for(i=0;i<256;i=i+1)begin
     y=4+(((i+7)/2)&3);
     pixel(i,y==7?(i<8?31:20):y);
   end
   line(5);pixel(0,15);pixel(1,14);line(6);pixel(0,0);
   checkreg(8'h4a,1);
   vw(8'h4b,31);vw(8'h4a,1);checkreg(8'h4a,5);
   vw(8'h4a,6);checkreg(8'h4a,3);
   wait(fpga.vpos==240);repeat(6) @(negedge clk);checkreg(8'h4a,0);
   put(18'h3f905,0);wait(fpga.vpos==0);line(4);pixel(0,20);
   $display("PASS affine scanout split, key/sprite priority, clamp/wrap, atomic configuration and disable");
   $finish;
 end
 initial begin #50000000;$fatal(1,"scanout timeout");end
endmodule
