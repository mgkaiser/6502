`include "bus_arbiter.v"
module bus_arbiter_tb;
 reg clk=0,reset=1,request=0;
 wire grant,ready;
 always #5 clk=~clk;
 mgk_bus_arbiter dut(clk,reset,request,grant,ready);
 initial begin
 #12; reset=0;
 @(posedge clk); #1; request=1;
 if(!ready || grant) $fatal(1,"premature grant");
 @(negedge clk); #1;
 if(ready || !grant) $fatal(1,"missing grant");
 repeat(4) begin @(posedge clk); #1; if(ready || !grant) $fatal(1,"lost grant"); end
 request=0;
 if(ready) $fatal(1,"premature resume");
 @(negedge clk); #1;
 if(!ready || grant) $fatal(1,"missing resume");
 $display("bus arbiter PASS"); $finish;
 end
endmodule
