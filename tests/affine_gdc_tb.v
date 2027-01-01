`timescale 1ns/1ps
`include "reu.v"
`ifdef AFFINE_FPGA
`include "video_chip_fpga.v"
`else
`include "video_chip.v"
`endif
// Both actual video backends, REU DMA and registered GDC list handshake.
// Use their public register buses, not hierarchical memory injection.
module affine_gdc_tb;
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
`ifdef AFFINE_FPGA
  video_chip_fpga #(.PIXEL_DIV(4)) video(.clk(clk),.fast_clk(fast_clk),.reset(reset),
`else
  video_chip #(.PIXEL_DIV(4)) video(.clk(clk),.reset(reset),
`endif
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
  `ifdef AFFINE_TRIANGLE
  localparam CASES=12,LIST_BYTES=131;
`else
  localparam CASES=35,LIST_BYTES=54;
`endif
  localparam CASE_BYTES=2+LIST_BYTES+66;
  reg [7:0] bytes[0:CASES*CASE_BYTES-1];
  reg [7:0] actual;
  integer c,i,x,y,n,gdc_irqs=0;
  always @(posedge clk) if(!reset && gdc_irq)gdc_irqs=gdc_irqs+1;
  initial begin
    `ifdef AFFINE_TRIANGLE
    $readmemh("tests/affine_triangle_vectors.hex",bytes);
`else
    $readmemh("tests/affine_vectors.hex",bytes);
`endif
    repeat(10) @(negedge clk);reset=0;
    vw(8'hf4,1);
    // Atlas with nontrivial row stride and padding.
    ptr(18'h30000);
    for(y=0;y<4;y=y+1)
      for(x=0;x<7;x=x+1)vw(8'hf3,x<4?8'(4*y+x):8'hdd);
    for(c=0;c<CASES;c=c+1)begin
      n=c*CASE_BYTES;
      ptr(18'h10fff);
      for(i=0;i<68;i=i+1)vw(8'hf3,8'ha5);
      ptr(18'h20000);
      for(i=0;i<LIST_BYTES;i=i+1)vw(8'hf3,bytes[n+2+i]);
      // Transfer each binary list using actual VRAM-to-REU DMA.
      rw(2,0);rw(3,0);rw(9,2);rw(4,0);rw(5,0);rw(6,0);
      rw(7,LIST_BYTES);rw(8,0);rw(1,8'h83);
      rr=0;#1;wait(reu_busy===1'b0);repeat(2) @(negedge clk);
      if(rq!==8'h02)$fatal(1,"affine DMA status %h",rq);
      vw(8'h37,0);vw(8'h38,0);vw(8'h39,0);
      vw(8'h3a,bytes[n]);vw(8'h3b,0);
      vw(8'h3f,1);vw(8'h36,25);
      // CPU accesses contend with the list's VRAM reads/writes; the
      // unrelated source pointer cannot redirect or corrupt the affine texel.
      ptr(18'h20000);
      repeat(250)begin
        vread(actual);
        vr=8'h36;#1;
      end
      vr=8'h36;#1;
      wait(vq[0]===1'b0);repeat(2) @(negedge clk);
      if(vq!==bytes[n+1]||gdc_irqs!=c+1)
        $fatal(1,"affine vector %0d status=%h expected=%h IRQs=%0d",c,vq,bytes[n+1],gdc_irqs);
      ptr(18'h10fff);vread(actual);
      if(actual!==8'ha5)$fatal(1,"affine lower guard");
      for(i=0;i<66;i=i+1)begin
        vread(actual);
        if(actual!==bytes[n+2+LIST_BYTES+i])
          $fatal(1,"affine case %0d byte %0d actual=%h expected=%h",c,i,actual,bytes[n+2+LIST_BYTES+i]);
      end
      vread(actual);if(actual!==8'ha5)$fatal(1,"affine upper guard");
    end
    ptr(18'h30000);
    for(y=0;y<4;y=y+1)for(x=0;x<7;x=x+1)begin
      vread(actual);
      if(actual!==(x<4?8'(4*y+x):8'hdd))$fatal(1,"texture mutated");
    end
    $display("PASS affine %0d pixel/status vectors through actual video and REU DMA",CASES);
    $finish;
  end
  initial begin #50000000;$fatal(1,"affine timeout");end
endmodule
