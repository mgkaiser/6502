`include "reu.v"
module reu_tb;
 reg clk=0;always #5 clk=~clk;
 reg reset=1,cs=0,we=0,grant=0;
 reg [3:0] addr=0;reg [7:0] din=0;
 wire [7:0] dout,ram_din;wire busy,event_irq,ram_we,ram_request;
 wire [15:0] ram_addr;
 reg [7:0] ram[0:65535];reg [7:0] ram_dout;
 wire vr_req,vr_we;
 wire [17:0] vr_addr;
 wire [7:0] vr_din;
 reg [7:0] vr_dout;
 reg [7:0] video_mem[0:262143];
 reg allow_video=0;
 wire vr_grant=vr_req && allow_video;
 integer i,hits=0;
 always @(posedge clk) if(vr_grant)begin
  if(vr_we)video_mem[vr_addr]<=vr_din;
  else vr_dout<=video_mem[vr_addr];
 end
 mgk_reu #(.A(18)) dut(clk,reset,cs,we,addr,din,dout,busy,event_irq,grant,ram_addr,ram_din,ram_dout,ram_we,ram_request,vr_req,vr_we,vr_addr,vr_din,vr_dout,vr_grant,1'b0,24'b0,,,,,,,1'b0,1'b0,1'b0,,);
 always @(posedge clk)begin
  ram_dout<=ram[ram_addr];if(ram_we)ram[ram_addr]<=ram_din;
  if(event_irq)hits<=hits+1;
 end
 task wr(input [3:0] a,input [7:0] d);begin
  @(negedge clk);cs=1;we=1;addr=a;din=d;
  @(negedge clk);cs=0;we=0;
 end endtask
 task status(input [7:0] expected);begin
  @(negedge clk);addr=0;#1;if(dout!==expected)$fatal(1,"status %h expected %h",dout,expected);
 end endtask
 task finish_dma;begin
  grant=1;wait(!busy);repeat(2)@(negedge clk);grant=0;status(2);
 end endtask
 initial begin
  repeat(2)@(negedge clk);reset=0;
  for(i=0;i<16;i=i+1)ram[16'h1000+i]=i^8'ha5;
  wr(2,0);wr(3,8'h10);wr(4,8'hf8);wr(5,8'hff);wr(6,1);
  wr(7,16);wr(8,0);wr(10,1);wr(1,8'h80);
  status(1);if(!ram_request)$fatal(1,"missing RAM request");repeat(5)@(negedge clk);status(1);
  finish_dma;
  wr(3,8'h20);wr(1,8'h81);finish_dma;
  for(i=0;i<16;i=i+1)if(ram[16'h2000+i] !== (8'ha5 ^ i[7:0]))$fatal(1,"round trip %d",i);
  wr(11,8'h5a);wr(1,8'h82);
  status(1);
  while(busy)begin
   if(ram_request || ram_we || grant)$fatal(1,"fill claims main RAM");
   @(negedge clk);
  end
  status(2);
  wr(1,8'h81);finish_dma;
  for(i=0;i<16;i=i+1)if(ram[16'h2000+i]!==8'h5a)$fatal(1,"fill %d",i);
  wr(3,8'hbf);wr(1,8'h81);status(4);
  wr(3,8'h20);wr(6,4);wr(1,8'h80);status(4);
  wr(0,4);status(0);
  if(hits!=6)$fatal(1,"IRQ count %d",hits);
  wr(6,0);wr(4,0);wr(5,0);wr(2,8'hf8);wr(3,8'hff);wr(9,1);
  for(i=0;i<16;i=i+1)video_mem[18'h1fff8+i]=i^8'hc3;
  wr(1,8'h83);status(1);
  repeat(5)@(negedge clk);
  if(!busy || ram_request || !vr_req)$fatal(1,"VRAM read wait");
  allow_video=1;wait(!busy);status(2);
  wr(2,0);wr(3,0);wr(9,3);wr(1,8'h84);
  wait(!busy);status(2);
  for(i=0;i<16;i=i+1)if(video_mem[18'h30000+i] !== (8'hc3 ^ i[7:0]))$fatal(1,"VRAM round trip %d",i);
  wr(2,8'hff);wr(3,8'hff);wr(1,8'h84);status(4);
  // Descriptor at $0100: source $0200, destination $0210, one identity vertex.
  dut.mem[18'h100]=0;dut.mem[18'h101]=2;dut.mem[18'h102]=0;
  dut.mem[18'h103]=16;dut.mem[18'h104]=2;dut.mem[18'h105]=0;
  dut.mem[18'h106]=1;dut.mem[18'h107]=0;
  for(i=0;i<9;i=i+1)begin dut.mem[18'h108+i*2]=0;dut.mem[18'h109+i*2]=0;end
  dut.mem[18'h109]=1;dut.mem[18'h111]=1;dut.mem[18'h119]=1;
  for(i=0;i<6;i=i+1)dut.mem[18'h11a+i]=0;
  dut.mem[18'h200]=0;dut.mem[18'h201]=1;dut.mem[18'h202]=0;dut.mem[18'h203]=2;dut.mem[18'h204]=0;dut.mem[18'h205]=3;
  wr(0,4); // clear the earlier deliberate REU range error
  wr(13,0);wr(14,1);wr(15,8'h80);
  wait(!busy);repeat(2)@(negedge clk);
  if(dut.mem[18'h210]!==0||dut.mem[18'h211]!==1||dut.mem[18'h212]!==0||dut.mem[18'h213]!==2||dut.mem[18'h214]!==0||dut.mem[18'h215]!==3) begin
   $display("geom bytes %h %h %h %h %h %h status=%h cfg=%d bulkbusy=%b bulkdone=%b bulkerr=%b completed=%d desc=%h matrix=%h",dut.mem[18'h210],dut.mem[18'h211],dut.mem[18'h212],dut.mem[18'h213],dut.mem[18'h214],dut.mem[18'h215],dout,dut.geom_cfg_state,dut.geom_bulk_busy,dut.geom_bulk_done,dut.geom_bulk_error,dut.geometry_bulk.completed,dut.geom_desc,dut.geom_desc[64+:144]);
   $fatal(1,"REU geometry result");
  end
  status(2);
  // Extended descriptor via ordinary RAM DMA, not hierarchical memory writes.
  for(i=0;i<40;i=i+1)ram[16'h3000+i]=0;
  ram[16'h3001]=4; // source $0400
  ram[16'h3003]=16;ram[16'h3004]=4; // destination $0410
  ram[16'h3006]=2;
  ram[16'h3009]=1;ram[16'h3011]=1;ram[16'h3019]=1;
  ram[16'h3020]=100;ram[16'h3023]=1;ram[16'h3024]=128;ram[16'h3026]=120;
  ram[16'h3100]=0;ram[16'h3101]=1;ram[16'h3102]=128;ram[16'h3103]=0;ram[16'h3104]=0;ram[16'h3105]=2;
  ram[16'h3106]=0;ram[16'h3107]=254;ram[16'h3108]=0;ram[16'h3109]=255;ram[16'h310a]=0;ram[16'h310b]=2;
  wr(2,0);wr(3,8'h30);wr(4,0);wr(5,3);wr(6,0);wr(7,40);wr(8,0);wr(1,8'h80);finish_dma;
  wr(3,8'h31);wr(5,4);wr(7,12);wr(1,8'h80);finish_dma;
  wr(13,0);wr(14,3);wr(15,8'hc0);status(1);
  while(busy)begin
   if(ram_request||ram_we||vr_req)$fatal(1,"geometry claims CPU or VRAM bus");
   @(negedge clk);
  end
  status(2);wr(0,2);status(0);
  wr(3,8'h32);wr(4,16);wr(1,8'h81);finish_dma;
  if({ram[16'h3205],ram[16'h3204],ram[16'h3203],ram[16'h3202],ram[16'h3201],ram[16'h3200]}!==48'h0200_0091_00b2 ||
     {ram[16'h320b],ram[16'h320a],ram[16'h3209],ram[16'h3208],ram[16'h3207],ram[16'h3206]}!==48'h0200_0046_001c)
   $fatal(1,"REU projected DMA round trip");
  // Extended descriptor must not wrap past physical REU capacity.
  wr(13,8'he0);wr(14,8'hff);wr(15,8'hc3);status(4);
  wr(0,4);status(0);
  // Polygon command: reuse extended descriptor, three vertices, clipped output.
  dut.mem[18'h306]=3;dut.mem[18'h303]=32;
  dut.mem[18'h400]=0;dut.mem[18'h401]=0;dut.mem[18'h402]=0;dut.mem[18'h403]=0;dut.mem[18'h404]=0;dut.mem[18'h405]=0;
  dut.mem[18'h406]=0;dut.mem[18'h407]=2;dut.mem[18'h408]=0;dut.mem[18'h409]=0;dut.mem[18'h40a]=0;dut.mem[18'h40b]=2;
  dut.mem[18'h40c]=0;dut.mem[18'h40d]=0;dut.mem[18'h40e]=0;dut.mem[18'h40f]=2;dut.mem[18'h410]=0;dut.mem[18'h411]=2;
  wr(13,0);wr(14,3);wr(15,8'ha0);status(1);
  while(busy)begin if(ram_request||ram_we||vr_req)$fatal(1,"polygon claims CPU bus");@(negedge clk);end
  status(2);
  if(dut.mem[18'h420]!==8'd4||{dut.mem[18'h426],dut.mem[18'h425],dut.mem[18'h424],dut.mem[18'h423],dut.mem[18'h422],dut.mem[18'h421]}!==48'h0100_00dc_0080)$fatal(1,"REU polygon output");
  wr(0,2);status(0);
  // Same positive-winding polygon is discarded when culling is enabled.
  wr(15,8'hb0);wait(!busy);status(2);
  if(dut.mem[18'h420]!==0)$fatal(1,"REU backface culling");
  wr(0,2);status(0);
  // Viewport command: shift center X so the triangle crosses the right edge.
  dut.mem[18'h324]=220;
  wr(15,8'ha8);wait(!busy);status(2);
  if(dut.mem[18'h420]!==4)$fatal(1,"viewport polygon count");
  for(i=0;i<4;i=i+1)begin
   if(dut.mem[18'h422+i*6]!==0||dut.mem[18'h424+i*6]!==0||dut.mem[18'h423+i*6]>239)$fatal(1,"viewport polygon bounds");
  end
  wr(0,2);status(0);
  // Emit a directly executable GDC list with color 7, page 1.
  dut.mem[18'h328]=7;dut.mem[18'h329]=0;dut.mem[18'h32a]=0;dut.mem[18'h32b]=1;
  wr(15,8'hac);wait(!busy);status(2);
  if(dut.mem[18'h420]!==5||dut.mem[18'h421]!==4||dut.mem[18'h425]!==7||dut.mem[18'h428]!==1||dut.mem[18'h431]!==8'hff)$fatal(1,"GDC list header");
  for(i=0;i<4;i=i+1)if(dut.mem[18'h42a+i*2]>239)$fatal(1,"GDC list Y");
  wr(0,2);status(0);
  wr(15,8'hbc);wait(!busy);status(2);
  if(dut.mem[18'h420]!==8'hff)$fatal(1,"culled GDC list");
  wr(0,2);status(0);
  // Scene: two identical double-sided faces, distinct colors, one clear.
  dut.mem[18'h300]=0;dut.mem[18'h301]=5;dut.mem[18'h303]=0;dut.mem[18'h304]=6;dut.mem[18'h306]=2;
  dut.mem[18'h500]=3;dut.mem[18'h501]=9;dut.mem[18'h562]=3;dut.mem[18'h563]=10;
  for(i=0;i<18;i=i+1)begin dut.mem[18'h502+i]=dut.mem[18'h400+i];dut.mem[18'h564+i]=dut.mem[18'h400+i];end
  wr(15,8'hec);wait(!busy);status(2);
  if(dut.mem[18'h600]!==2||dut.mem[18'h609]!==5||dut.mem[18'h60e]!==9||dut.mem[18'h61a]!==5||dut.mem[18'h61f]!==10||dut.mem[18'h62b]!==8'hff)$fatal(1,"scene list");
  wr(0,2);status(0);
  // Move second face farther away; sorted list must emit its color first.
  dut.mem[18'h569]=3;dut.mem[18'h56f]=3;dut.mem[18'h575]=3;
  wr(15,8'hec);wait(!busy);status(2);
  if(dut.mem[18'h60e]!==10)$fatal(1,"depth order");
  wr(0,2);status(0);
  wr(15,8'he4);wait(!busy);status(2);
  if(dut.mem[18'h60e]!==9)$fatal(1,"submission order");
  wr(0,2);status(0);
  // Optional lighting: positive Z normal is dark; reverse winding is bright.
  dut.mem[18'h32b]=8'h81;
  wr(15,8'he4);wait(!busy);status(2);
  if(dut.mem[18'h60e]!==8||dut.mem[18'h608]!==1)$fatal(1,"dark shade or surface");
  wr(0,2);status(0);
  for(i=0;i<6;i=i+1)begin dut.mem[18'h508+i]=dut.mem[18'h40c+i];dut.mem[18'h50e+i]=dut.mem[18'h406+i];end
  wr(15,8'he4);wait(!busy);status(2);
  if(dut.mem[18'h60e]!==9)$fatal(1,"angled shade");
  wr(0,2);status(0);dut.mem[18'h32b]=1;
  // One object-local face, identity matrix and +1 X translation.
  dut.mem[18'h306]=1;dut.mem[18'h32b]=8'h41;dut.mem[18'h324]=128;
  for(i=0;i<24;i=i+1)dut.mem[18'h562+i]=0;
  dut.mem[18'h563]=1;dut.mem[18'h56b]=1;dut.mem[18'h573]=1;
  dut.mem[18'h575]=1;
  wr(15,8'he4);wait(!busy);status(2);
  if(dut.mem[18'h609]!==5||dut.mem[18'h608]!==1)$fatal(1,"object list");
  wr(0,2);status(0);
  // Sorted object-local records must step by 122 bytes in BOTH passes.
  // Clone the first face, translate the second one farther along Z,
  // and verify far-to-near order (different colors).
  for(i=0;i<122;i=i+1)dut.mem[18'h57a+i]=dut.mem[18'h500+i];
  dut.mem[18'h57b]=10;
  dut.mem[18'h5f3]=1; // second object's translation Z high byte
  dut.mem[18'h306]=2;
  wr(15,8'hec);wait(!busy);status(2);
  if(dut.mem[18'h60e]!==10||dut.mem[18'h60a]!==3||dut.mem[18'h61d]!==9)$fatal(1,"sorted object stride");
  wr(0,2);status(0);dut.mem[18'h32b]=1;
  dut.mem[18'h306]=2;wr(15,8'ha0);wait(!busy);status(4);wr(0,4);status(0);
  $display("REU POLYGON PASS");
  $display("REU PROJECTED DMA PASS");
  $display("REU PASS");$finish;
 end
 initial begin #300000;$fatal(1,"timeout");end
endmodule
