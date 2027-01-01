// Simulation only: no alternative CPU, ROM, bus, or filesystem.
// Keep the actual board top and connect its external SPI pins to the
// same SDHC device used by the native RTL reference. Read-only probes
// let the regression compare state without injecting guest data.
`include "6502_fpga.v"
`include "sd_card_sim.v"
module mgk_fpga_fixture(
    input clk,fast_clk,reset,restore_n,
    input [7:0] keycode,
    output keystrobe,hsync,vsync,
    output [31:0] rgb,
    output sd_cs_n,sd_sclk,sd_mosi,sd_miso,
    input [17:0] probe_addr,
    output [7:0] probe_vram,probe_reu,
    output [1:0] mode,page,
    output flip,
    output [2:0] gdc_status,reu_status,reu_op,
    output [23:0] reu_source,
    output [17:0] reu_video,char_base,
    output [15:0] reu_length,
    output [7:0] map_width,
    output [8:0] raster_x,raster_y
);
    top_fpga dut(
        .clk(clk),.fast_clk(fast_clk),.reset(reset),.restore_n(restore_n),
        .keycode(keycode),.keystrobe(keystrobe),.hsync(hsync),.vsync(vsync),.rgb(rgb),
        .sd_cs_n(sd_cs_n),.sd_sclk(sd_sclk),.sd_mosi(sd_mosi),.sd_miso(sd_miso)
    );
    sd_card_sim card(.cs_n(sd_cs_n),.sclk(sd_sclk),.mosi(sd_mosi),.miso(sd_miso));

    assign mode=dut.video.display_mode;
    assign page=dut.video.active_page;
    assign flip=dut.video.flip_override;
    assign gdc_status={dut.video.gdc.error,dut.video.gdc.done,dut.video.gdc.busy};
    assign reu_status={dut.reu.error|dut.reu.geom_error_latch,
                       dut.reu.done|dut.reu.geom_done_latch,dut.reu.busy};
    assign reu_op=dut.reu.operation;
    assign reu_source=dut.reu.reu_cfg;
    assign reu_video={dut.reu.vram_hi,dut.reu.host_cfg};
    assign reu_length=dut.reu.len_cfg;
    assign char_base=dut.video.char_base;
    assign map_width=dut.video.map_width;
    assign raster_x=dut.video.hpos;
    assign raster_y=dut.video.vpos;
    assign probe_reu=dut.reu.mem[probe_addr];

    // FPGA VRAM partitions general byte RAM, sprite descriptors/flags
    // and RGB palette. Reassemble the *same* byte-oriented public VRAM
    // view as VPEEK; never drive any of these arrays from the host.
    localparam [17:0] SPR=18'h3f900,PAL=18'h3fd00;
    wire [17:0] desc_delta=probe_addr-SPR,pal_delta=probe_addr-PAL;
    wire [9:0] desc_offset=desc_delta[9:0],pal_offset=pal_delta[9:0];
    wire [7:0] palette_index=8'(pal_offset/3);
    wire [1:0] palette_channel=2'(pal_offset%3);
    wire [127:0] descriptor=dut.video.vram.descriptors[desc_offset[9:4]];
    wire [23:0] palette_rgb=dut.video.vram.palette[palette_index];
    assign probe_vram=probe_addr<SPR ? dut.video.vram.general[probe_addr] :
        probe_addr<PAL ? (desc_offset[3:0]==4'd5 ?
            dut.video.vram.sprite_flags[desc_offset[9:4]] : descriptor[{desc_offset[3:0],3'b000}+:8]) :
        palette_rgb[(2-palette_channel)*8+:8];
endmodule
