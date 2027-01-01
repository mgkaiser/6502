`ifndef VIDEO_CHIP_FPGA_H
`define VIDEO_CHIP_FPGA_H
`include "hvsync_generator.v"
`include "vram_fpga.v"
`include "gdc.v"
`include "affine_scanout.v"

// FPGA video controller: same register ABI and arbitration as video_chip.v,
// with a scheduled, synchronous, dual-clock VRAM backend.
module video_chip_fpga(clk, fast_clk, reset, cs, reg_addr, we, din, dout, hsync, vsync, rgb, nmi, irq, irq_ack, vblank_event, raster_event, collision_event, dma_request,dma_we,dma_addr,dma_din,dma_dout,dma_grant,gdc_event,list_request,list_addr,list_data,list_valid,list_error,auto_start,auto_addr,auto_length,auto_ready,auto_done,auto_error,auto_present,auto_page);
  output gdc_event,list_request;
  output [23:0] list_addr;
  input [7:0] list_data;
  input list_valid,list_error;
  input auto_start;
  input [23:0] auto_addr;
  input [15:0] auto_length;
  output auto_ready,auto_done,auto_error;
  input auto_present;
  input [1:0] auto_page;
  input dma_request,dma_we;
  input [17:0] dma_addr;
  input [7:0] dma_din;
  output [7:0] dma_dout;
  output dma_grant;
  parameter PIXEL_DIV = 1;
  input clk, fast_clk, reset, cs, we;
  input [7:0] reg_addr;
  input [7:0] din;
  output [7:0] dout;
  output hsync, vsync;
  output [31:0] rgb;
  output reg nmi, irq;
  output vblank_event, raster_event, collision_event;
  input irq_ack;
  wire raster_ready,raster_done,raster_error;
  reg auto_active,auto_wait_flip,auto_bad;
  reg [1:0] auto_target;
  reg [1:0] flip_page,active_page;
  reg flip_pending,flip_done,flip_override;
  wire auto_reject=auto_present&&(auto_page==active_page||auto_page==3);
  assign auto_ready=raster_ready&&!flip_pending&&!auto_active;
  assign auto_done=auto_active&&(auto_wait_flip?(!flip_pending&&flip_done):(!auto_present&&raster_done));
  assign auto_error=auto_active&&(raster_error||auto_bad);
  always @(posedge clk)begin
    if(reset)begin auto_active<=0;auto_wait_flip<=0;auto_target<=0;auto_bad<=0;end
    else if(auto_start&&auto_ready)begin auto_active<=1;auto_wait_flip<=0;auto_target<=auto_page;auto_bad<=auto_reject;end
    else if(auto_done||auto_error)begin auto_active<=0;auto_wait_flip<=0;end
    else if(auto_active&&auto_present&&raster_done)auto_wait_flip<=1;
  end
  reg [7:0] ext_data [0:57];
  wire collision_any;
  assign collision_event = ext_data[37][1] && collision_any;
  reg nmi_enable, irq_enable;
  reg [7:0] irq_line;
  reg [8:0] previous_vpos;
  wire [8:0] hpos, vpos;
  wire new_line = (vpos != previous_vpos);
  assign vblank_event = new_line && vpos == 9'd240;
  assign raster_event = new_line && vpos < 9'd240 && vpos == {1'b0, irq_line};

  wire display_on;
  wire [7:0] vram_cpu_data;

  // VRAM address pointer and byte-advance register.
  reg [17:0] vram_address;
  reg [7:0] vram_advance;
  reg [1:0] display_mode;
  reg [31:0] frame_count, frame_snapshot, missed_count, missed_snapshot;
  reg [2:0] present_interval, present_phase;
  wire present_boundary = present_phase == 0;
  always @(posedge clk) begin
    if(reset) begin flip_page<=0;active_page<=0;flip_pending<=0;flip_done<=0;flip_override<=0;frame_count<=0;frame_snapshot<=0;missed_count<=0;missed_snapshot<=0;present_interval<=1;present_phase<=0;end
    else begin
      if(vblank_event) begin
        frame_count<=frame_count+1;
        if(present_boundary) begin
          present_phase<=present_interval-1;
          if(present_interval!=1 && !flip_pending) missed_count<=missed_count+1;
        end else present_phase<=present_phase-1;
      end
      if(cs && we && reg_addr==8'h40 && !flip_pending && din>=1 && din<=4) begin
        present_interval<=din[2:0];present_phase<=0;missed_count<=0;
      end
      if(cs && we && reg_addr==8'h41) begin frame_snapshot<=frame_count;missed_snapshot<=missed_count;end
      if(vblank_event && present_boundary && flip_pending) begin active_page<=flip_page;flip_pending<=0;flip_done<=1;flip_override<=1;end
      if(auto_active&&auto_present&&raster_done&&!auto_wait_flip&&!auto_bad)begin flip_page<=auto_target;flip_pending<=1;flip_done<=0;end
      else if(cs && we && reg_addr==8'hFF && !flip_pending && !auto_active) begin
        if(din[7] && din[1:0]!=3) begin flip_page<=din[1:0];flip_pending<=1;flip_done<=0;end
        else if(din[6]) begin flip_override<=0;flip_done<=0;end
      end
    end
  end
  integer e;
  wire [17:0] bitmap_base = {ext_data[2][1:0],ext_data[1],ext_data[0]};
  wire [17:0] char_base = {ext_data[5][1:0],ext_data[4],ext_data[3]};
  wire [17:0] fg_base = {ext_data[8][1:0],ext_data[7],ext_data[6]};
  wire [17:0] bg_base = {ext_data[11][1:0],ext_data[10],ext_data[9]};
  wire [17:0] color2_base = {ext_data[14][1:0],ext_data[13],ext_data[12]};
  wire [17:0] color3_base = {ext_data[17][1:0],ext_data[16],ext_data[15]};
  wire [17:0] glyph_base = {ext_data[20][1:0],ext_data[19],ext_data[18]};
  wire [10:0] scroll_x = {ext_data[22][2:0],ext_data[21]};
  wire [10:0] scroll_y = {ext_data[24][2:0],ext_data[23]};
  wire [7:0] map_width = ext_data[25], map_height = ext_data[26];
  always @(posedge clk) begin
    if(reset) begin
      for(e=0;e<58;e=e+1) ext_data[e] = 0;
      ext_data[1] = 8'h0;
      ext_data[4] = 8'h0;
      ext_data[7] = 8'h4;
      ext_data[10] = 8'h8;
      ext_data[13] = 8'hc;
      ext_data[16] = 8'h10;
      ext_data[19] = 8'h18;
      ext_data[25] = 32; ext_data[26] = 30;
    end else if(cs && we) begin
      if(reg_addr<8'h36) ext_data[reg_addr] = din;
    end
  end
  wire [7:0] collisions;
  wire [2:0] collision_select = reg_addr[2:0] - 3'd5;
  wire blit_busy;
  wire collision_clear = cs && we && reg_addr==8'h25 && din[0];
  wire blit_start = cs && we && reg_addr==8'h26 && din[0];
  wire [17:0] vram_increment =
      (vram_advance == 8'h00) ? 18'd256 : {10'b0, vram_advance};

  wire [7:0] gdc_data,gdc_dout;
  wire [7:0] scan_dout;
  wire scan_active,scan_miss_toggle;
  wire [119:0] scan_config;
  mgk_affine_scan_config affine_scan(.clk(clk),.reset(reset),.cs(cs),.we(we),
    .reg_addr(reg_addr),.din(din),.vblank(vblank_event),.miss_toggle(scan_miss_toggle),
    .dout(scan_dout),.active(scan_active),.active_cfg(scan_config));
  // Undefined registers read as $FF; writes are ignored.
  assign dout =
      (reg_addr == 8'h40) ? {5'b0,present_interval} :
      (reg_addr == 8'h41) ? {5'b0,present_phase} :
      (reg_addr >= 8'h42 && reg_addr <= 8'h45) ? frame_snapshot[(reg_addr-8'h42)*8 +: 8] :
      (reg_addr >= 8'h46 && reg_addr <= 8'h49) ? missed_snapshot[(reg_addr-8'h46)*8 +: 8] :
      (reg_addr >= 8'h4A && reg_addr <= 8'h59) ? scan_dout :
      (reg_addr == 8'hFF) ? {flip_pending,flip_done,flip_override,3'b0,active_page} :
      (reg_addr == 8'hF0) ? vram_address[7:0] :
      (reg_addr == 8'hF1) ? vram_address[15:8] :
      (reg_addr == 8'hF2) ? {6'b0, vram_address[17:16]} :
      (reg_addr == 8'hF3) ? vram_cpu_data :
      (reg_addr == 8'hF4) ? vram_advance :
      (reg_addr == 8'hF5) ? {6'b0, display_mode} :
      (reg_addr == 8'hF6) ? {6'b0, irq_enable, nmi_enable} :
      (reg_addr == 8'hF7) ? irq_line :
      (reg_addr>=8'h1D && reg_addr<=8'h24) ? collisions :
      (reg_addr==8'h26) ? {7'b0,blit_busy} :
      (reg_addr>=8'h36 && reg_addr<=8'h3f) ? gdc_dout :
      (reg_addr<8'h36) ? ext_data[reg_addr] :
                               8'hFF;

  // I/O register writes and VRAM data accesses are performed on
  // phi2 rising edges. CPU read data is captured on the following
  // falling edge by the 65C02 core.
  always @(posedge clk) begin
    if (reset) begin
      vram_address <= 18'h00000;
      vram_advance <= 8'h01;
      display_mode <= 2'b00;
    end else if (cs && we) begin
      case (reg_addr)
        8'hF0: vram_address[7:0]  <= din;
        8'hF1: vram_address[15:8] <= din;
        8'hF2: vram_address[17:16] <= din[1:0]; // Upper six bits ignored.
        8'hF3: vram_address      <= vram_address + vram_increment;
        8'hF4: vram_advance       <= din;
        8'hF5: display_mode       <= din[1:0];
        default: ;
      endcase
    end else if (cs && !we &&
                 reg_addr == 8'hF3) begin
      // A data-port read consumes one byte and advances the pointer.
      vram_address <= vram_address + vram_increment;
    end
  end

  // One-shot sources. IRQ remains asserted until the CPU accepts it.
  // NMI is edge-sensitive in this CPU core.
  always @(posedge clk) begin
    if (reset) begin
      nmi_enable <= 0;
      irq_enable <= 0;
      irq_line <= 0;
      previous_vpos <= 0;
      nmi <= 0;
      irq <= 0;
    end else begin
      previous_vpos <= vpos;
      nmi <= 0;
      if (irq_ack) irq <= 0;
      if(ext_data[37][1] && collision_any && !irq_ack) irq <= 1;
      if (cs && we && reg_addr == 8'hF6) begin
        nmi_enable <= din[0];
        irq_enable <= din[1];
        if (!din[1]) irq <= 0;
      end
      if (cs && we && reg_addr == 8'hF7)
        irq_line <= din;
      // Trigger wins over a simultaneous enable write.
      if (new_line && vpos == 9'd240 && nmi_enable) begin
        nmi <= 1;
        nmi_enable <= 0;
      end
      if (new_line && vpos < 9'd240 && vpos == {1'b0, irq_line} && irq_enable) begin
        irq <= 1;
        irq_enable <= 0;
      end
    end
  end

  wire vram_cpu_write = cs && we &&
                        (reg_addr == 8'hF3);
  wire vram_cpu_read = cs && !we &&
                       (reg_addr == 8'hF3);

  // CPU data accesses have priority. Renderer retains its separate fetch port.
  assign dma_grant = !reset && dma_request && !vram_cpu_write && !vram_cpu_read;
  assign dma_dout = vram_cpu_data;
  wire gdc_request,gdc_grant,gdc_we;
  wire [17:0] gdc_addr;
  assign gdc_grant = !reset && gdc_request && !dma_grant && !vram_cpu_write && !vram_cpu_read && !blit_busy;
`ifdef MGK1_NO_GDC
  assign gdc_request=0;assign gdc_we=0; assign gdc_addr=0; assign gdc_data=0; assign gdc_dout=8'hff;
  assign gdc_event=0; assign list_request=0; assign list_addr=0;
  assign raster_ready=1; assign raster_done=0; assign raster_error=auto_start;
`else
  mgk_gdc gdc(.clk(clk),.reset(reset),.cs(cs && reg_addr>=8'h36 && reg_addr<=8'h3f),.we(we),.reg_addr(reg_addr[3:0]),.din(din),.dout(gdc_dout),.request(gdc_request),.grant(gdc_grant),.addr(gdc_addr),.data(gdc_data),.vram_we(gdc_we),.vram_din(vram_cpu_data),.event_irq(gdc_event),.list_request(list_request),.list_addr(list_addr),.list_data(list_data),.list_valid(list_valid),.list_error(list_error),.auto_start(auto_start&&auto_ready&&!auto_reject),.auto_addr(auto_addr),.auto_length(auto_length),.auto_ready(raster_ready),.auto_done(raster_done),.auto_error(raster_error));
`endif
  hvsync_generator #(.PIXEL_DIV(PIXEL_DIV)) hvsync_gen (
    .clk(clk),
    .reset(reset),
    .hsync(hsync),
    .vsync(vsync),
    .display_on(display_on),
    .hpos(hpos),
    .vpos(vpos)
  );

  wire [23:0] vram_rgb;
  VRAM_fpga vram (
    .fast_clk(fast_clk),
    .clk(clk),
    .reset(reset),
    .display_mode(display_mode),
    .scan_active(scan_active),.scan_config(scan_config),.scan_miss_toggle(scan_miss_toggle),
    .bitmap_base(flip_override ? {active_page,16'b0} : bitmap_base),
    .char_base(char_base),
    .fg_base(fg_base),
    .bg_base(bg_base),
    .color2_base(color2_base),
    .color3_base(color3_base),
    .glyph_base(glyph_base),
    .scroll_x(scroll_x),
    .scroll_y(scroll_y),
    .map_width(map_width),
    .map_height(map_height),
    .split_line(ext_data[27]), .split_mode(ext_data[28][1:0]), .split_enable(ext_data[28][7]),
    .collision_clear(collision_clear), .collisions(collisions), .collision_select(collision_select), .collision_any(collision_any),
    .blit_start(blit_start), .blit_fill(din[1]), .blit_busy(blit_busy),
    .blit_src({ext_data[41][1:0],ext_data[40],ext_data[39]}),
    .blit_dst({ext_data[44][1:0],ext_data[43],ext_data[42]}),
    .blit_width({ext_data[46],ext_data[45]}), .blit_height({ext_data[48],ext_data[47]}),
    .blit_src_stride({ext_data[50],ext_data[49]}), .blit_dst_stride({ext_data[52],ext_data[51]}),
    .blit_value(ext_data[53]),
    .pixel_x(hpos[7:0]),
    .pixel_y(vpos[7:0]),
    .raster_x(hpos),
    .raster_y(vpos),
    .rgb(vram_rgb),
    .cpu_addr(dma_grant ? dma_addr : gdc_grant ? gdc_addr : vram_address),
    .cpu_din(dma_grant ? dma_din : gdc_grant ? gdc_data : din),
    .cpu_dout(vram_cpu_data),
    .cpu_we(vram_cpu_write || (dma_grant && dma_we) || (gdc_grant && gdc_we)),
    .cpu_re(vram_cpu_read || (dma_grant && !dma_we) || (gdc_grant && !gdc_we))
  );

  // Browser pixel format: opaque ABGR (0xFFBBGGRR).
  assign rgb = display_on
      ? {8'hFF, vram_rgb[7:0], vram_rgb[15:8], vram_rgb[23:16]}
      : 32'hFF000000;

endmodule
`endif
