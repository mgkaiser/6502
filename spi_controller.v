`ifndef SPI_H
`define SPI_H
// SPI mode 0, MSB first. $7FFB data, $7FFC control/status.
// Control bit 0: select card. Status bit 7: busy, bit 0: selected.
module spi_controller(input clk,reset,cs,we,addr,input [7:0] din,
 output [7:0] dout,output reg sd_cs_n,sd_sclk,sd_mosi,input sd_miso);
 reg busy,slow;
 reg [3:0] divider;
 reg [7:0] tx,rx,result;
 reg [2:0] bitnum;
 assign dout=addr ? {busy,5'b0,slow,!sd_cs_n} : result;
 always @(posedge clk) begin
  if(reset) begin
   busy<=0;slow<=1;divider<=0;sd_cs_n<=1;sd_sclk<=0;sd_mosi<=1;
   tx<=0;rx<=0;result<=8'hff;bitnum<=0;
  end else if(busy) begin
   if(slow && divider!=4'd15) divider<=divider+4'd1;
   else begin
   divider<=0;
   if(!sd_sclk) begin
    sd_sclk<=1;
    rx<={rx[6:0],sd_miso};
   end else begin
    sd_sclk<=0;
    if(bitnum==3'd7) begin busy<=0;result<=rx;sd_mosi<=1;end
    else begin bitnum<=bitnum+3'd1;tx<={tx[6:0],1'b1};sd_mosi<=tx[6];end
   end
  end
  end else if(cs && we) begin
   if(addr) begin sd_cs_n<=!din[0];slow<=din[1];end
   else begin busy<=1;divider<=0;tx<=din;rx<=0;bitnum<=0;sd_mosi<=din[7];end
  end
 end
endmodule
`endif
