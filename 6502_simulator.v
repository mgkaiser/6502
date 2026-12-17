`include "bus_arbiter.v"
`include "cpu_speed.v"
`include "reu.v"
`include "timers.v"
`include "math_accel.v"
`include "irq_controller.v"
`include "spi_controller.v"
`include "sd_card_sim.v"
`include "ALU.v"
`include "cpu_65c02.v"
`include "ram.v"
`include "rom.v"
`include "video_chip.v"
`include "keyboard.v"

module top(clk, reset, hsync, vsync, rgb, keycode, keystrobe);
  input [7:0] keycode;
  output keystrobe;

  // Browser captures one pixel per system clock; keep raster undivided.
  parameter PIXEL_DIV = 1;
  // Virtual CPU rate reference; browser wall time is not hardware time.
  parameter CPU_RATE_HZ = 8000000;
  input clk, reset;
  output hsync, vsync;
  output [31:0] rgb;

  // 65C02 program memory bus.
  wire [15:0] addr_bus
 `ifndef MGK1_NO_DIAGNOSTICS
 /* verilator public_flat_rd */
 `endif
;
  wire [7:0] data_bus_in;
  wire [7:0] data_bus_out;
  wire write_enable;

  // New CPU map: 48 KiB less I/O, 8 KiB banked, 8 KiB fixed.
  wire io_select = addr_bus[15:8] == 8'hBF;
  wire video_select = (addr_bus>=16'hBF40 && addr_bus<=16'hBF49) || (addr_bus[15:6] == 10'h2FC) || (addr_bus[15:3] == 13'h17FE) || addr_bus==16'hBFFF;
  wire legacy_io = addr_bus[15:4] == 12'hBFF;
  wire ram_select = addr_bus < 16'hBF00;
  wire rom_select = addr_bus >= 16'hC000;
  wire list_request,list_valid,list_error;
  wire auto_start,auto_ready,auto_done,auto_error,auto_present;
  wire [1:0] auto_page;
  wire [23:0] auto_addr;
  wire [15:0] auto_length;
  wire [23:0] list_addr;
  wire [7:0] list_data;
  wire video_dma_request,video_dma_we,video_dma_grant;
  wire [17:0] video_dma_addr;
  wire [7:0] video_dma_din,video_dma_dout;
  wire ready
 `ifndef MGK1_NO_DIAGNOSTICS
 /* verilator public_flat_rd */
 `endif
;
  wire dma_grant, dma_busy, dma_event, dma_we, dma_request;
  wire [15:0] dma_addr;
  wire [7:0] dma_data, reu_data;
  wire reu_select = addr_bus[15:4]==12'hBFC;
  wire cpu_tick
 `ifndef MGK1_NO_DIAGNOSTICS
 /* verilator public_flat_rd */
 `endif
;
  wire [7:0] cpu_mhz;
  wire cpu_access = ready && cpu_tick && !reset;
  mgk_cpu_speed #(.SYSTEM_HZ(CPU_RATE_HZ)) cpu_speed(
    .clk(clk),.reset(reset),.write_speed(cpu_access && write_enable && addr_bus==16'hBFED),
    .din(data_bus_out),.speed(cpu_mhz),.tick(cpu_tick));
  wire [15:0] ram_addr = dma_grant ? dma_addr : addr_bus;
  mgk_bus_arbiter arb(.clk(clk),.reset(reset),.request(dma_request),.grant(dma_grant),.ready(ready));
  mgk_reu reu(.clk(clk),.reset(reset),.cs(reu_select && cpu_access),.we(write_enable),
    .addr(addr_bus[3:0]),.din(data_bus_out),.dout(reu_data),.busy(dma_busy),
    .event_irq(dma_event),.grant(dma_grant),.ram_addr(dma_addr),.ram_din(dma_data),
    .ram_dout(ram_data),.ram_we(dma_we),.ram_request(dma_request),
    .vram_request(video_dma_request),.vram_we(video_dma_we),.vram_addr(video_dma_addr),
    .vram_din(video_dma_din),.vram_dout(video_dma_dout),.vram_grant(video_dma_grant),.list_request(list_request),.list_addr(list_addr),.list_data(list_data),.list_valid(list_valid),.list_error(list_error),.auto_start(auto_start),.auto_addr(auto_addr),.auto_length(auto_length),.auto_ready(auto_ready),.auto_done(auto_done),.auto_error(auto_error),.auto_present(auto_present),.auto_page(auto_page));

  wire [7:0] ram_data;
  wire [7:0] rom_data;
  reg [7:0] rom_bank
 `ifndef MGK1_NO_DIAGNOSTICS
 /* verilator public_flat_rd */
 `endif
;
  wire bank_select = addr_bus == 16'hBFFD;
  always @(posedge clk) begin
    if (reset) rom_bank <= 8'd0;
    else if (cpu_access && bank_select && write_enable) rom_bank <= data_bus_out;
  end
  reg [31:0] bench_cycles,bench_snapshot;
  wire bench_select=addr_bus[15:2]==14'h2FFA;
  always @(posedge clk) begin
    if(reset) begin bench_cycles<=0;bench_snapshot<=0;end
    else begin
      bench_cycles<=bench_cycles+32'd1;
      if(cpu_access && write_enable && bench_select) begin
        if(data_bus_out==0) bench_cycles<=0;
        else bench_snapshot<=bench_cycles;
      end
    end
  end
  wire [7:0] bench_data=addr_bus[1:0]==0?bench_snapshot[7:0]:
    addr_bus[1:0]==1?bench_snapshot[15:8]:
    addr_bus[1:0]==2?bench_snapshot[23:16]:bench_snapshot[31:24];
  wire [7:0] math_data;
  wire math_select=addr_bus[15:4]==12'hBFB;
  mgk_math math_unit(.clk(clk),.reset(reset),.cs(cpu_access && math_select),.we(write_enable),.addr(addr_bus[3:0]),.din(data_bus_out),.dout(math_data));
  wire [7:0] timer_data;
  wire [3:0] timer_events;
  wire timer_select = addr_bus[15:4] == 12'hBF9;
  mgk_timers timers(.clk(clk),.reset(reset),.cs(cpu_access && (timer_select)),.we(write_enable),.addr(addr_bus[3:0]),.din(data_bus_out),.dout(timer_data),.events(timer_events));
  wire [7:0] irq_data;
  wire irq_select = addr_bus[15:4] == 12'hBF8;
  wire vblank_event, raster_event, collision_event,gdc_event;
  wire legacy_nmi, legacy_irq;
  wire [7:0] io_read_data, keyboard_data;
  wire restore;
  wire keyboard_select = legacy_io && (addr_bus[3:0]>=4'd8 && addr_bus[3:0]<=4'd10);
  keyboard kbd(.clk(clk),.reset(reset),.keycode(keycode),.keystrobe(keystrobe),.cs(cpu_access && (keyboard_select)),.we(write_enable),.addr(addr_bus[1:0]),.din(data_bus_out),.dout(keyboard_data),.restore(restore));

  wire spi_select = addr_bus == 16'hBFFB || addr_bus == 16'hBFFC;
  wire [7:0] spi_data;
  wire sd_cs_n, sd_sclk, sd_mosi, sd_miso;
  sd_card_sim card(.cs_n(sd_cs_n),.sclk(sd_sclk),.mosi(sd_mosi),.miso(sd_miso));
  spi_controller spi(.clk(clk),.reset(reset),.cs(cpu_access && (spi_select)),.we(write_enable),
    .addr(addr_bus==16'hBFFC),.din(data_bus_out),.dout(spi_data),
    .sd_cs_n(sd_cs_n),.sd_sclk(sd_sclk),.sd_mosi(sd_mosi),.sd_miso(sd_miso));
  // IO reads take priority over RAM; ROM occupies $C000-$FFFF.
  assign data_bus_in = rom_select ? rom_data :
                       bank_select ? rom_bank :
                       reu_select ? reu_data :
                       spi_select ? spi_data :
                       keyboard_select ? keyboard_data :
                       video_select ? io_read_data :
                       irq_select ? irq_data :
                       addr_bus==16'hBFED ? cpu_mhz :
                       addr_bus==16'hBFEC ? PIXEL_DIV :
                       bench_select ? bench_data :
                       math_select ? math_data :
                       timer_select ? timer_data :
                       io_select ? 8'hFF :
                                    ram_data;

  RAM_sync #(.A(16), .D(8)) ram (
    .clk(clk),
    .addr(ram_addr),
    .din(dma_grant ? dma_data : data_bus_out),
    .dout(ram_data),
    .we(dma_grant ? dma_we : (cpu_access && write_enable && ram_select))
  );

  ROM_sync #(
    .A(14),
    .D(8)
  ) rom (
    .clk(clk),
    .addr(addr_bus[13:0]),
    .dout(rom_data),
    .bank(rom_bank[7:4]==0 ? rom_bank[3:0] : 4'd15)
  );

  
  wire nmi, irq, irq_ack;
  wire sync;
  assign nmi=restore;
  irq_controller intc(.clk(clk),.reset(reset),.cs(cpu_access && (irq_select)),.we(write_enable),.addr(addr_bus[3:0]),.din(data_bus_out),.dout(irq_data),.sources({19'b0,timer_events,1'b0,collision_event,2'b0,gdc_event,dma_event,1'b0,raster_event,vblank_event}),.irq(irq));

  cpu_65c02 cpu (
    .phi2(clk),
    .reset(reset),
    .AB(addr_bus),
    .DI_s1(data_bus_in),
    .DO(data_bus_out),
    .WE(write_enable),
    .IRQ(irq),
    .IRQ_ACK(irq_ack),
    .NMI(nmi),
    .RDY(ready && cpu_tick),
    .SYNC(sync)
  );

  video_chip #(.PIXEL_DIV(PIXEL_DIV)) video (
    .clk(clk),
    .reset(reset),
    .cs(cpu_access && (video_select)),
    .reg_addr(addr_bus[7:0]),
    .we(write_enable),
    .din(data_bus_out),
    .dout(io_read_data),
    .hsync(hsync),
    .vsync(vsync),
    .rgb(rgb),
    .nmi(legacy_nmi),
    .irq(legacy_irq),
    .irq_ack(irq_ack),
    .vblank_event(vblank_event),.raster_event(raster_event),.collision_event(collision_event),.gdc_event(gdc_event),
    .dma_request(video_dma_request),.dma_we(video_dma_we),.dma_addr(video_dma_addr),
    .dma_din(video_dma_din),.dma_dout(video_dma_dout),.dma_grant(video_dma_grant),.list_request(list_request),.list_addr(list_addr),.list_data(list_data),.list_valid(list_valid),.list_error(list_error),.auto_start(auto_start),.auto_addr(auto_addr),.auto_length(auto_length),.auto_ready(auto_ready),.auto_done(auto_done),.auto_error(auto_error),.auto_present(auto_present),.auto_page(auto_page)
  );

`ifdef VERILATOR
  wire [8:0] native_x /* verilator public_flat_rd */ = video.hpos;
  wire [8:0] native_y /* verilator public_flat_rd */ = video.vpos;
`ifndef MGK1_NO_DIAGNOSTICS
  wire [1:0] native_mode /* verilator public_flat_rd */ = video.display_mode;
`endif
`ifndef MGK1_NO_DIAGNOSTICS
  wire [17:0] native_base /* verilator public_flat_rd */ = video.vram.bitmap_base;
`endif
`ifndef MGK1_NO_DIAGNOSTICS
  wire [17:0] native_pixel_addr /* verilator public_flat_rd */ = video.vram.pixel_addr;
`endif
`ifndef MGK1_NO_DIAGNOSTICS
  wire [7:0] native_index /* verilator public_flat_rd */ = video.vram.pixel_index;
`endif
`ifndef MGK1_NO_DIAGNOSTICS
  wire [7:0] native_first /* verilator public_flat_rd */ = video.vram.mem[65536];
`endif
`ifndef MGK1_NO_DIAGNOSTICS
  wire [23:0] native_palette1 /* verilator public_flat_rd */ = {video.vram.mem[18'h3fd03],video.vram.mem[18'h3fd04],video.vram.mem[18'h3fd05]};
`endif
`endif
endmodule
