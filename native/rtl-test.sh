#!/usr/bin/env bash
# Run the checked-in RTL regressions and both tops; no user SD image is opened.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/rtl
{
    echo "MGK-1 shared RTL and FPGA-target regression"
    git rev-parse HEAD 2>/dev/null || true
    iverilog -V 2>&1 | sed -n '1p'
    verilator --version
    for tb in rom_bank irq timers reu bus_arbiter math geometry geometry_project geometry_clip geometry_polygon viewport_clip geometry_bulk cpu_speed gdc gdc_list fpga_top fpga_gdc fpga_video; do
        echo "=== ${tb}_tb ==="
        iverilog -g2012 -I. -s "${tb}_tb" -o "build/rtl/${tb}_tb" "tests/${tb}_tb.v"
        vvp "build/rtl/${tb}_tb"
    done
    python3 tests/affine_vectors.py --check
    iverilog -g2012 -I. -s affine_gdc_tb -o build/rtl/affine_shared tests/affine_gdc_tb.v
    vvp build/rtl/affine_shared
    iverilog -g2012 -I. -DAFFINE_FPGA -s affine_gdc_tb -o build/rtl/affine_fpga tests/affine_gdc_tb.v
    vvp build/rtl/affine_fpga
    python3 tests/affine_triangle_vectors.py --check
    iverilog -g2012 -I. -DAFFINE_TRIANGLE -s affine_gdc_tb -o build/rtl/triangle_shared tests/affine_gdc_tb.v
    vvp build/rtl/triangle_shared
    iverilog -g2012 -I. -DAFFINE_TRIANGLE -DAFFINE_FPGA -s affine_gdc_tb -o build/rtl/triangle_fpga tests/affine_gdc_tb.v
    vvp build/rtl/triangle_fpga
    iverilog -g2012 -I. -s affine_scanout_tb -o build/rtl/affine_scanout tests/affine_scanout_tb.v
    vvp build/rtl/affine_scanout
    iverilog -g2012 -I. -s video_tb -o build/rtl/video_tb video_chip.v tests/video_tb.v
    vvp build/rtl/video_tb
    iverilog -g2012 -I. -s top -o build/rtl/browser 6502_simulator.v
    iverilog -g2012 -I. -s top_fpga -o build/rtl/fpga 6502_fpga.v
    verilator --lint-only -Wno-fatal --top-module top -I. 6502_simulator.v
    verilator --lint-only -Wno-fatal --top-module top_fpga -I. 6502_fpga.v
    echo "Shared RTL and FPGA-target regression: PASS"
} 2>&1 | tee build/results.txt
