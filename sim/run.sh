#!/bin/sh
# Simulate the SAR ADC DC test with Icarus Verilog (12 or newer).
#   sh sim/run.sh          run the test
#   sh sim/run.sh -DDUMP   also write sim/out/tb_sar_adc.vcd (for GTKWave)
cd "$(dirname "$0")" || exit 1
mkdir -p out
iverilog -g2012 -Wall -Wno-timescale "$@" -o out/tb_sar_adc.vvp ../rtl/*.sv tb_sar_adc.sv && vvp -n out/tb_sar_adc.vvp
