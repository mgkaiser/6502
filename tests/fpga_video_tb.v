`timescale 1ns/1ps
`include "video_chip_fpga.v"
`include "video_chip.v"
// Write the same public video registers to the BRAM-oriented FPGA renderer
// and functional RTL renderer. Compare presented pixels, not private arrays.
module fpga_video_tb;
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
 integer i;
 initial begin
   repeat(10) @(negedge clk);reset=0;
   checkreg(8'h19,32);checkreg(8'h1a,30);checkreg(8'h07,4);checkreg(8'h13,24);
   // Fill and copy across strided rows; untouched padding must remain 0.
   vw(8'hf4,1);
   ptr(18'h2000);for(i=0;i<12;i=i+1)vw(8'hf3,i+1);
   ptr(18'h2100);for(i=0;i<12;i=i+1)vw(8'hf3,0);
   fill(18'h2100,4,2,6,8'h5a);
   ptr(18'h2100);for(i=0;i<12;i=i+1)get(i%6<4?8'h5a:0);
   blit_dims(18'h2000,18'h2100,4,2,6,6);
   ptr(18'h2600);
   vw(8'h26,1);
   // External VRAM DMA steals the shared port; the CPU can still win an
   // individual access. A copy's synchronous read must survive preemption.
   @(negedge clk);dreq=1;dwe=1;da=18'h2601;dd=8'h99;
   repeat(2) @(negedge clk);
   cs=1;we=1;ra=8'hf3;di=8'h66;#1;
   if(gf!==0||gr!==0)$fatal(1,"CPU VRAM access did not preempt REU");
   @(negedge clk);cs=0;we=0;
   repeat(4) @(negedge clk);dreq=0;dwe=0;
   idle;ptr(18'h2100);for(i=0;i<12;i=i+1)get(i%6<4?i+1:0);
   ptr(18'h2600);get(8'h66);get(8'h99);
   // Zero-sized operation is rejected.
   blit_dims(0,18'h2100,0,1,0,0);vw(8'h26,3);checkreg(8'h26,0);
   $display("PASS FPGA synchronous fill/copy, stride, zero size and CPU/REU priority");

   // Non-legacy map bases, finite map wrap, odd X scroll and glyph rows.
   ptr(18'h3fd00);for(i=0;i<16;i=i+1)begin vw(8'hf3,i);vw(8'hf3,i);vw(8'hf3,i);end
   base(8'h00,18'h10000);base(8'h03,18'h4000);base(8'h06,18'h4100);
   base(8'h09,18'h4200);base(8'h0c,18'h4300);base(8'h0f,18'h4400);base(8'h12,18'h4500);
   vw(8'h19,3);vw(8'h1a,2);scroll(5,4);
   ptr(18'h4000);vw(8'hf3,0);vw(8'hf3,1);vw(8'hf3,2);vw(8'hf3,2);vw(8'hf3,0);vw(8'hf3,1);
   ptr(18'h4100);for(i=1;i<=6;i=i+1)vw(8'hf3,i);
   ptr(18'h4200);for(i=0;i<6;i=i+1)vw(8'hf3,7);
   ptr(18'h4300);for(i=0;i<6;i=i+1)vw(8'hf3,8);
   ptr(18'h4400);for(i=0;i<6;i=i+1)vw(8'hf3,9);
   ptr(18'h4500);for(i=0;i<24;i=i+1)vw(8'hf3,i<8?8'ha5:i<16?8'h3c:8'h96);
   vw(8'hf5,1);line(4);pixel(0,4);pixel(2,7);
   vw(8'hf5,2);line(8);pixel(0,4);pixel(2,8);
   $display("PASS FPGA programmable tile maps, odd scroll, wrap and 1/2bpp");

   // Split into bitmap at y=16; scroll x=255 and y=224 -> row 0 at y=16.
   fill(18'h10000,256,1,256,1);
   put(18'h100ff,2);put(18'h10000,3);scroll(255,224);
   vw(8'h1b,16);vw(8'h1c,8'h80);line(16);pixel(0,2);pixel(1,3);
   $display("PASS FPGA split mode, programmable bitmap base and 256x240 wrapping");

   // Sprites: flipped X and Y, hidden winning sprite must not reveal
   // underlying sprite, transparent pixel must; expanded 2bpp clipped at x255.
   vw(8'h1c,0);vw(8'hf5,0);scroll(0,216);
   fill(18'h10000,256,1,256,0);
   put(18'h10000,5);put(18'h1000a,1);put(18'h100ff,1);
   ptr(18'h22000);for(i=0;i<8;i=i+1)vw(8'hf3,i==7?3:0);
   ptr(18'h22008);for(i=0;i<8;i=i+1)vw(8'hf3,255);
   ptr(18'h22010);for(i=0;i<8;i=i+1)vw(8'hf3,8'h40);
   sprite(0,10,24,18'h22000,8'h71,3,0,0);
   sprite(8,10,24,18'h22008,1,4,0,0);
   sprite(63,255,24,18'h22010,8'h0f,0,6,7);
   vw(8'h25,2);line(24);pixel(0,5);pixel(10,1);pixel(11,3);pixel(12,4);pixel(255,0);
   checkreg(8'h1d,1);checkreg(8'h1e,1);checkreg(8'h24,0);
   if(cif!==1||cir!==1)$fatal(1,"collision level IRQ absent");
   put(18'h3f905,0);put(18'h3f985,0);put(18'h3fcf5,0);
   // Sticky until cleared; disable and wait for prefetch mailbox to drain.
   wait(fpga.vpos==30);checkreg(8'h1d,1);checkreg(8'h1e,1);
   vw(8'h25,3);checkreg(8'h1d,0);checkreg(8'h1e,0);
   if(cif!==0||cir!==0)$fatal(1,"collision clear failed");
   $display("PASS FPGA sprite flips, priority, palette-zero opacity, clipping, sticky collisions/IRQ");

   // Worst overlap: all 64 expanded sprites, must finish the line within
   // the specified 16 fast clocks/pixel and report every collision bit.
   scroll(0,200);
   for(i=0;i<64;i=i+1)sprite(i,20,40,18'h22008,7,i==0?3:4,0,0);
   line(40);pixel(20,3);pixel(35,3);pixel(36,0);
   for(i=0;i<8;i=i+1)checkreg(8'h1d+i,8'hff);
   if(cif!==1||cir!==1)$fatal(1,"all-sprite collision IRQ absent");
   $display("PASS FPGA full 64-sprite line deadline and collision bitmap");
   $finish;
 end
 initial begin #10000000;$fatal(1,"FPGA video differential timeout");end
endmodule
