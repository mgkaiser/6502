`timescale 1ns/1ps
`include "reu.v"
`include "video_chip_fpga.v"
// Real FPGA video backend, REU DMA and registered GDC list handshake.
// Use their public register buses, not hierarchical memory injection.
module fpga_gdc_tb;
  reg clk=0,fast_clk=0,reset=1;
  always #20 clk=~clk;
  always #5 fast_clk=~fast_clk;
  reg vcs=0,vwe=0,rcs=0,rwe=0;
  reg [7:0] vr=0,vd=0,rd=0;
  reg [3:0] rr=0;
  wire [7:0] vq,rq;
  wire hsync,vsync;
  wire [31:0] rgb;
  wire dma_request,dma_we,dma_grant,dma_irq,gdc_irq,reu_busy;
  wire [17:0] dma_addr;
  wire [7:0] dma_din,dma_dout,list_data;
  wire list_request,list_valid,list_error,auto_start,auto_ready,auto_done,auto_error,auto_present;
  wire [23:0] list_addr,auto_addr;
  wire [15:0] auto_length;
  wire [1:0] auto_page;

  mgk_reu reu(.clk(clk),.reset(reset),.cs(rcs),.we(rwe),.addr(rr),.din(rd),.dout(rq),
    .busy(reu_busy),.event_irq(dma_irq),.grant(1'b0),.ram_addr(),.ram_din(),
    .ram_dout(8'b0),.ram_we(),.ram_request(),
    .vram_request(dma_request),.vram_we(dma_we),.vram_addr(dma_addr),
    .vram_din(dma_din),.vram_dout(dma_dout),.vram_grant(dma_grant),
    .list_request(list_request),.list_addr(list_addr),.list_data(list_data),
    .list_valid(list_valid),.list_error(list_error),.auto_start(auto_start),
    .auto_addr(auto_addr),.auto_length(auto_length),.auto_ready(auto_ready),
    .auto_done(auto_done),.auto_error(auto_error),.auto_present(auto_present),.auto_page(auto_page));
  video_chip_fpga #(.PIXEL_DIV(4)) video(.clk(clk),.fast_clk(fast_clk),.reset(reset),
    .cs(vcs),.we(vwe),.reg_addr(vr),.din(vd),.dout(vq),
    .hsync(hsync),.vsync(vsync),.rgb(rgb),.nmi(),.irq(),.irq_ack(1'b0),
    .vblank_event(),.raster_event(),.collision_event(),.gdc_event(gdc_irq),
    .dma_request(dma_request),.dma_we(dma_we),.dma_addr(dma_addr),
    .dma_din(dma_din),.dma_dout(dma_dout),.dma_grant(dma_grant),
    .list_request(list_request),.list_addr(list_addr),.list_data(list_data),
    .list_valid(list_valid),.list_error(list_error),.auto_start(auto_start),
    .auto_addr(auto_addr),.auto_length(auto_length),.auto_ready(auto_ready),
    .auto_done(auto_done),.auto_error(auto_error),.auto_present(auto_present),.auto_page(auto_page));

  task vw(input [7:0] a,input [7:0] b);
    begin @(negedge clk);vcs=1;vwe=1;vr=a;vd=b;@(negedge clk);vcs=0;vwe=0;end
  endtask
  task rw(input [3:0] a,input [7:0] b);
    begin @(negedge clk);rcs=1;rwe=1;rr=a;rd=b;@(negedge clk);rcs=0;rwe=0;end
  endtask
  task ptr(input [17:0] a);
    begin vw(8'hf0,a[7:0]);vw(8'hf1,a[15:8]);vw(8'hf2,{6'b0,a[17:16]});end
  endtask
  task vread(output [7:0] d);
    begin
      @(negedge clk);vcs=1;vwe=0;vr=8'hf3;
      @(posedge clk);#1;d=vq;
      @(negedge clk);vcs=0;
    end
  endtask
  integer i,x,y,dma_irqs=0,gdc_irqs=0;
  reg [7:0] bytes[0:24];
  reg [7:0] actual,expected;
  always @(posedge clk) begin
    if(!reset && dma_irq)dma_irqs=dma_irqs+1;
    if(!reset && gdc_irq)gdc_irqs=gdc_irqs+1;
  end

  initial begin
    // Same rectangle and triangle as the standalone shared RTL regression.
    bytes[0]=2;bytes[1]=2;bytes[2]=3;bytes[3]=4;bytes[4]=5;bytes[5]=77;
    bytes[6]=0;bytes[7]=0;bytes[8]=1;
    bytes[9]=5;bytes[10]=3;bytes[11]=0;bytes[12]=0;bytes[13]=0;bytes[14]=99;
    bytes[15]=0;bytes[16]=0;bytes[17]=1;bytes[18]=10;bytes[19]=10;bytes[20]=20;
    bytes[21]=10;bytes[22]=10;bytes[23]=20;bytes[24]=255;
    repeat(10) @(negedge clk);reset=0;
    // Initialize the inspected rectangle and triangle area through CPU port.
    vw(8'hf4,1);
    for(y=0;y<=21;y=y+1)begin
      ptr(18'h10000+y*256);
      for(x=0;x<=21;x=x+1)vw(8'hf3,0);
    end
    ptr(18'h20000);
    for(i=0;i<25;i=i+1)vw(8'hf3,bytes[i]);
    // Copy the list from VRAM to REU with actual two-phase DMA.
    rw(2,0);rw(3,0);rw(9,2);rw(4,0);rw(5,0);rw(6,0);
    rw(7,25);rw(8,0);rw(10,1);rw(1,8'h83);
    rr=0;#1;wait(reu_busy===1'b0);repeat(2) @(negedge clk);
    if(rq!==8'h02||dma_irqs!=1)$fatal(1,"FPGA VRAM-to-REU status=%h IRQs=%0d",rq,dma_irqs);
    // GDC consumes the transferred list through the real REU handshake.
    vw(8'h37,0);vw(8'h38,0);vw(8'h39,0);vw(8'h3a,25);vw(8'h3b,0);
    vw(8'h3f,1);vw(8'h36,25);
    wait(vq[0]===1'b0);repeat(2) @(negedge clk);
    if(vq!==8'h02||gdc_irqs!=1)$fatal(1,"FPGA GDC status=%h IRQs=%0d",vq,gdc_irqs);
    // Read every affected pixel back through the FPGA CPU VRAM port.
    for(y=0;y<=21;y=y+1)begin
      ptr(18'h10000+y*256);
      for(x=0;x<=21;x=x+1)begin
        expected=0;
        if(x>=2&&x<=4&&y>=3&&y<=5)expected=77;
        if(x>=10&&y>=10&&x+y<30)expected=99;
        vread(actual);
        if(actual!==expected)$fatal(1,"FPGA GDC pixel (%0d,%0d) expected=%0d observed=%0d",x,y,expected,actual);
      end
    end
    $display("PASS FPGA video/REU DMA/GDC list handshake, IRQs and rectangle/triangle pixels");
    $finish;
  end
  initial begin #20000000;$fatal(1,"FPGA GDC timeout");end
endmodule
