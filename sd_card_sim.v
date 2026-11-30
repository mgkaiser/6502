`ifndef SD_CARD_SIM_H
`define SD_CARD_SIM_H
// SPI SDHC model, volatile 4 MiB backing store. No filesystem shortcuts.
// Sample MOSI on rising edge, shift MISO on falling edge.
module sd_card_sim(input cs_n,sclk,mosi,output miso);
 reg [7:0] storage[0:4194303];
 reg [7:0] inbyte,outbyte;
 reg [2:0] bits;
 reg [2:0] cmdpos;
 reg [5:0] cmd;
 reg [31:0] arg;
 reg idle,app;
 reg [3:0] state;
 reg [22:0] offset;
 reg [9:0] count;
 reg [7:0] response;
 integer i;
 assign miso=cs_n ? 1'b1 : outbyte[7];
 initial begin
  idle=1;app=0;state=0;bits=0;cmdpos=0;outbyte=8'hff;inbyte=0;
  for(i=0;i<4194304;i=i+1) storage[i]=0;
  // FAT16 superfloppy: 8192 sectors, two 32-sector FATs, 512 root entries.
  storage[0]=8'heb;storage[1]=8'h3c;storage[2]=8'h90;
  storage[12]=2;storage[13]=1;storage[14]=1;storage[16]=2;
  storage[18]=2;storage[20]=32;storage[21]=8'hf8;storage[22]=32;
  storage[24]=32;storage[26]=64;storage[38]=8'h29;
  storage[510]=8'h55;storage[511]=8'haa;
  storage[512]=8'hf8;storage[513]=8'hff;storage[514]=8'hff;storage[515]=8'hff;
  storage[16896]=8'hf8;storage[16897]=8'hff;storage[16898]=8'hff;storage[16899]=8'hff;
 end
 always @(posedge sclk or posedge cs_n) begin
  if(cs_n) begin bits=0;cmdpos=0;state=0;inbyte=0;end
  else begin
   inbyte={inbyte[6:0],mosi};
   bits=bits+3'd1;
   if(bits==0) begin
    case(state)
     0: begin
      if(cmdpos==0) begin if(inbyte[7:6]==2'b01) begin cmd=inbyte[5:0];cmdpos=1;arg=0;end end
      else if(cmdpos<5) begin arg={arg[23:0],inbyte};cmdpos=cmdpos+3'd1;end
      else begin
       cmdpos=0;response=idle?8'h01:8'h00;count=0;
       case(cmd)
        0: begin idle=1;response=1;state=1;end
        8: state=2;
        9: begin if(idle) state=1;else state=12;end
        55: begin app=1;state=1;end
        41: begin if(app) begin idle=0;response=0;end else response=4;app=0;state=1;end
        58: state=3;
        16: state=1;
        17,24: begin
         if(idle || arg>=8192) begin response=8'h20;state=1;end
         else begin offset={arg[12:0],9'b0};state=cmd==17?4:7;end
        end
        default: begin response=8'h04;state=1;end
       endcase
      end
     end
     1: state=0;
     2,3: begin if(count==4) state=0;else count=count+10'd1;end
     4: begin state=5;count=0;end
     5: begin if(count==10'd512) begin state=6;count=0;end else count=count+10'd1;end
     6: begin if(count==1) state=0;else count=count+10'd1;end
     7: state=8;
     8: if(inbyte==8'hfe) begin state=9;count=0;end
     9: begin storage[offset+{13'b0,count}]=inbyte;if(count==511) begin state=10;count=0;end else count=count+10'd1;end
     10: begin if(count==1) state=11;else count=count+10'd1;end
     11: state=0;
     12: begin state=13;count=0;end
     13: begin if(count==18) state=0;else count=count+10'd1;end
     default: state=0;
    endcase
   end
  end
 end
 always @(negedge sclk or posedge cs_n) begin
  if(cs_n) outbyte=8'hff;
  else if(bits!=0) outbyte={outbyte[6:0],1'b1};
  else case(state)
   1,7: outbyte=response;
   2: case(count) 0:outbyte=response;3:outbyte=1;4:outbyte=8'haa;default:outbyte=0;endcase
   3: case(count) 0:outbyte=response;1:outbyte=8'hc0;2:outbyte=8'hff;3:outbyte=8'h80;default:outbyte=0;endcase
   4: outbyte=response;
   5: outbyte=count==0?8'hfe:storage[offset+{13'b0,count}-23'd1];
   6: outbyte=8'hff;
   11: outbyte=8'h05;
   12: outbyte=response;
   13: case(count)
    0:outbyte=8'hfe;
    1:outbyte=8'h40; // CSD version 2
    6:outbyte=8'h59; // READ_BL_LEN=9
    10:outbyte=8'h07; // C_SIZE=7: 8192 sectors
    16:outbyte=8'h01;
    17,18:outbyte=8'hff;
    default:outbyte=0;
   endcase
   default: outbyte=8'hff;
  endcase
 end
endmodule
`endif
