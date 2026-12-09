`include "geometry_bulk.v"
module geometry_bulk_tb;
 reg clk=0; always #5 clk=~clk;
 reg reset=1,start=0; reg [23:0] source=24'h20,destination=24'h40;
 reg [15:0] count=2; reg [143:0] matrix; reg [47:0] translation=48'h0000_0000_0100;
 wire busy,done,error,request,write; wire [15:0] completed; wire [23:0] address; wire [7:0] wdata;
 reg [7:0] mem[0:255]; wire [7:0] rdata=mem[address[7:0]]; wire ready=request; wire fault=address>=256;
 mgk_geometry_bulk #(.A(8)) dut(clk,reset,start,source,destination,count,matrix,translation,busy,done,error,completed,request,write,address,wdata,rdata,ready,fault,project_enable,16'd100,16'h0100,16'd128,16'd120);
 reg project_enable=0;
 integer i,n;
 localparam [143:0] ID={16'h0100,16'h0000,16'h0000,16'h0000,16'h0100,16'h0000,16'h0000,16'h0000,16'h0100};
 always @(posedge clk) if(request&&write&&ready&&!fault) mem[address[7:0]]<=wdata;
 task launch; begin
  @(negedge clk); start=1; @(negedge clk); start=0; n=0;
  while(busy&&n<300) begin @(negedge clk); n=n+1; end
  if(busy||!done||error) $fatal(1,"bulk timeout/error");
 end endtask
 initial begin
  for(i=0;i<256;i=i+1) mem[i]=0;
  repeat(2) @(negedge clk); reset=0; matrix=ID;
  mem[32]=0;mem[33]=1;mem[34]=0;mem[35]=2;mem[36]=0;mem[37]=3;
  mem[38]=0;mem[39]=4;mem[40]=0;mem[41]=5;mem[42]=0;mem[43]=6;
  launch;
  if(completed!=2||mem[64]!=0||mem[65]!=2||mem[66]!=0||mem[67]!=2||mem[68]!=0||mem[69]!=3||mem[70]!=0||mem[71]!=5||mem[72]!=0||mem[73]!=5||mem[74]!=0||mem[75]!=6) $fatal(1,"bulk output mismatch");
  source=24'h20;destination=24'h20;count=1;translation=0;launch;
  if(mem[32]!=0||mem[33]!=1||mem[34]!=0||mem[35]!=2||mem[36]!=0||mem[37]!=3) $fatal(1,"in-place mismatch");
  project_enable=1;destination=24'h40;source=24'h20;count=1;launch;
  if(mem[64]!=161||mem[65]!=0||mem[66]!=186||mem[67]!=0||mem[68]!=0||mem[69]!=3) $fatal(1,"projected bulk mismatch");
  project_enable=0;destination=24'h22;source=24'h20;count=2;
  @(negedge clk);start=1;@(negedge clk);start=0;
  if(!error||busy) $fatal(1,"overlap not rejected");
  $display("GEOMETRY BULK PASS");$finish;
 end
 initial begin #20000;$fatal(1,"timeout");end
endmodule
