`ifndef KEYBOARD_H
`define KEYBOARD_H
module keyboard(clk,reset,keycode,keystrobe,cs,we,addr,din,dout,restore);
input clk,reset,cs,we;
input [7:0] keycode,din;
input [1:0] addr;
output reg keystrobe;
output reg restore;
output [7:0] dout;
reg [7:0] fifo [0:15];
reg [3:0] head,tail;
reg [4:0] count;
reg accepted;
wire break_head = count!=0 && (fifo[head]==8'd3 || fifo[head]==8'd27);
reg [7:0] read_data;
wire pop = cs && !we && addr==2'd0 && count!=0;
wire flush = cs && we && addr==2'd2 && din[1];
wire push = keycode[7] && !accepted && (count<5'd16 || pop) && !flush && keycode[6:0]!=7'h1c;
assign dout = addr==2'd0 ? read_data : addr==2'd1 ? {6'b0,break_head,(count!=0)} : 8'd0;
always @(posedge clk) begin
 if(reset) begin head<=0;tail<=0;count<=0;accepted<=0;keystrobe<=0;read_data<=0;restore<=0;end
 else begin
  keystrobe<=0;
  restore<=0;
  if(keycode[7] && !accepted && keycode[6:0]==7'h1c) begin restore<=1;accepted<=1;keystrobe<=1;end
  if(!keycode[7]) accepted<=0;
  if(push) begin fifo[tail]<= {1'b0,keycode[6:0]};tail<=tail+4'd1;accepted<=1;keystrobe<=1;end
  if(cs && !we && addr==2'd0) begin
   if(pop) begin read_data<=fifo[head];head<=head+4'd1;end
   else read_data<=0;
  end
  if(flush) begin head<=0;tail<=0;count<=0;end
  else case ({push,pop})
   2'b10: count<=count+5'd1;
   2'b01: count<=count-5'd1;
   default: ;
  endcase
 end
end
endmodule
`endif
