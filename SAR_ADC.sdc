# SAR_ADC.sdc - timing constraints for the SAR ADC (DE10-Lite, 50 MHz)

create_clock -name CLK50 -period 20.000 [get_ports {MAX10_CLK1_50}]
derive_clock_uncertainty

# Asynchronous inputs: each one goes through a 2-flip-flop synchroniser in the design.
set_false_path -from [get_ports {KEY[*] SW[*] COMP_IN}]

# Slow outputs: displays, LEDs, the T&H switch, and the DAC's SPI pins. SPI runs at
# 5 MHz from registered outputs, so its edges are 100 ns apart, far longer than any
# pin delay; there is nothing to check against the 50 MHz clock.
set_false_path -to [get_ports {HEX0[*] HEX1[*] HEX2[*] HEX3[*] HEX4[*] HEX5[*] LEDR[*]}]
set_false_path -to [get_ports {TH_CTRL DAC_CS DAC_SCK DAC_SDI}]
