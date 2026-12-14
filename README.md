# 8-bit SAR ADC: an FPGA, one dual op amp and a DAC

An 8-bit successive-approximation ADC built from one MCP6002 dual op amp, an MCP4921 SPI DAC and a binary-search state machine on an Intel MAX 10 FPGA (Terasic DE10-Lite). I designed it in LTspice first, verified it in simulation, then measured it on the bench. The measurements showed a comparator effect that the simulation had missed, and adding it to the model made every measured trace line up.

![The circuit on the DE10-Lite: the breadboard on the Arduino shield, the display showing code 8E (1.830 V) and the LEDs showing the same code](docs/img/build.jpg)

*The circuit on the board. The display shows the code in hex (8E) and in volts (1.830), and LEDR7–LEDR0 show the same code.*

> A personal project after the second-year Circuits & Systems labs (ELEC50001) at Imperial College London. All the SystemVerilog here is my own. It doesn't use the course's modules: I wrote my own clock-enable generator, SPI DAC driver and binary-to-BCD converter for it.

## Results

| | |
|---|---|
| Resolution and rate | 8 bits, 2 kS/s (50 µs per bit, 500 µs per conversion) |
| DC accuracy | every code within ±1 LSB of the nearest code from 0 to 3.33 V (15 points against a multimeter) |
| Comparator (MCP6002 half, open loop) | GBW 0.84–0.94 MHz from the measured slopes, plus a saturation delay of up to about 20 µs |
| Model against the bench | with saturation added, the testbench reproduces all five measured comparator traces and their codes |
| FPGA resources | 328 logic elements (under 1 % of the device), 109 registers, no memory or multipliers |
| Timing | Fmax 217 MHz on the 50 MHz clock, fully constrained (.sdc, no unconstrained paths) |
| LTspice design | 83 kS/s with ideal parts; a deliberate resistor mismatch in the R-2R ladder raises its INL from ±0.11 to ±0.40 LSB |

## How it works

![Block diagram: tick_gen, sar_ctrl, mcp4921_dac, sync2 and the display in the FPGA; the MCP4921 DAC and the two halves of the MCP6002 on the breadboard](docs/img/fpga-blocks.png)

A SAR ADC finds the code with a binary search. The DAC makes a trial voltage, the comparator says whether the input is above it, and the logic keeps or clears one bit per comparison, MSB first. Eight comparisons pick one of 256 codes.

- **Analogue side:** half A of the MCP6002 buffers the input for the track-and-hold (220 Ω and 3.3 nF), and half B is the comparator: the held input on its + input, the DAC output on its − input. The MCP4921 on the lab shield is the DAC, with the 3.3 V rail as its reference.
- **FPGA:** `sar_ctrl` is a two-state FSM (TRACK, CONVERT) that steps once per 50 µs slot. A conversion is 2 track slots and 8 bit slots, so 500 µs. `mcp4921_dac` sends each trial over SPI at 5 MHz (a 3.3 µs frame), and the comparator output comes back through a 2-flip-flop synchroniser.
- **Rounding for free:** the 8-bit trial becomes the 12-bit DAC code as `trial × 16 − 8`. Every trial voltage then sits half an LSB low, so the thresholds fall at (n − ½) LSB and the converter rounds to the nearest code instead of truncating.
- **Display:** mV = (code × 3300 + 128) >> 8, so no divider is needed. A double-dabble converter feeds the 7-segment displays, which show V.mmm and the code in hex.
- **DC only:** the lab had no analogue switch (74HC4066), so the track-and-hold switch is a wire link. The FPGA still drives the switch signal, and everything else runs as it would with the switch. The measurements are all with DC inputs.

<img src="docs/img/sar-states.png" width="70%" alt="State diagram: TRACK for two slots, then CONVERT for eight, one bit per slot"/>

## From LTspice to real parts

I first built the whole converter in LTspice from near-ideal parts: a track-and-hold, an R-2R DAC, gate-level SAR logic built from a token-passing ring of flip-flops, and an ideal comparator. It ran at 83 kS/s, one bit per microsecond. The schematics are in [`ltspice/`](ltspice/), with `adc.asc` as the top level.

![LTspice: one conversion of the July design, VTH held at 2.718 V and the trials 128, 192, 160, 144, 136, 140, 138, 139](docs/img/ltspice-conversion.png)

**Testing a resistor mismatch.** In an R-2R ladder every node must see R looking down, which needs a 2R resistor at the bottom. I deliberately used R there to see what one wrong resistor does. Bit 0 then only weighs 0.75 LSB, and stepping the DAC through all 256 codes gives a DNL of up to +0.44 LSB and an INL of ±0.40 LSB. With the correct resistor the INL is ±0.11 LSB, and the rest comes from the switches' resistance. The schematics in `ltspice/` still have the deliberate 10 kΩ (`RS0`); change it to 20 kΩ for the correct ladder.

![Weight of each bit in the July DAC with the deliberate 10 kΩ mismatch and with the correct 20 kΩ: bit 0 is only 0.75 of its weight with the mismatch](docs/img/ltspice-ladder.png)

**The comparator sets the speed.** On the bench there is one MCP6002 on 3.3 V. An op amp used as a comparator is an integrator: its output moves at 2π × GBW × overdrive. So it needs 1.65 V / (2π × 1 MHz × overdrive) to reach the FPGA's threshold, which is 41 µs for half an LSB. That is why the design is 8 bits at 50 µs per bit (2 kS/s) rather than 12 bits or 10 kS/s.

![LTspice: time for the comparator output to reach 1.65 V against the overdrive](docs/img/comparator-delay.png)

## Verification

`sim/tb_sar_adc.sv` runs the real design in Icarus Verilog with behavioural models of the analogue parts. The DAC model decodes the actual SPI frames, and the comparator model integrates at 2π × 1 MHz × (V+ − V−) up to the slew rate. 9 of 12 DC inputs come out exact, and the other three, each within half an LSB of a threshold, come out 1 LSB off. All 384 SPI frames are valid.

![Testbench: one conversion at 0.503 V, the DAC trials, the comparator output and the decided bits](docs/img/tb-conversion.png)

## Measurements

The scope photos are flattened (perspective-corrected from the graticule corners) and labelled with the code tried in each 50 µs slot and the bit decided. One thing to know: the CH2 probe was on ×10 with the channel set to 1:1, so CH2 reads 10× low on screen. Every caption gives the true scale.

**DC accuracy.** Against a multimeter, every code was within ±1 of the nearest code (8 exact, 6 low, 1 high), with a mean offset of −0.36 LSB. The display reads up to 43 mV low because it assumes a 3.300 V reference and the rail is 3.330 V. With that corrected, the display is within −17 to +8 mV.

![Code error in LSB for each of the 15 inputs, measured against a multimeter](docs/img/m1-accuracy.png)

**The binary search on the DAC output.** Each slot shows one trial level, and they match the levels predicted from the code.

<p>
<img src="docs/img/dac-search-0v503.jpg" width="49%" alt="DAC output during a conversion of 0.503 V: 1.66, 0.83, 0.41, 0.62, 0.51, 0.46, 0.49, 0.50 V"/>
<img src="docs/img/dac-search-3v287.jpg" width="49%" alt="DAC output during a conversion at full scale: every trial kept, climbing to 3.31 V"/>
</p>

**The comparator output.** The bits can be read straight off the screen, because high at the end of a slot means keep. Two captures were especially useful:

<p>
<img src="docs/img/comparator-1v830.jpg" width="49%" alt="Comparator at 1.830 V: in bit 1's slot the output falls too slowly and crosses 1.65 V after the decision"/>
<img src="docs/img/comparator-0v348.jpg" width="49%" alt="Comparator at 0.348 V: a triangle in bit 2's slot as the output falls, then turns round"/>
</p>

- **0.348 V (right):** in bit 2's slot the input is just below the trial. The output falls through 1.65 V only 7.5 µs before the decision, then turns round when the next trial is below the input. The result is the triangle, and the decision was correct.
- **1.830 V (left):** in bit 1's slot the output stays at the rail for 24 µs before it starts to fall, and it crosses 1.65 V 4 µs too late. The FPGA kept bit 1, so the result is 142 where the nearest code is 141.

**Measured against the model.** I digitised the traces from the flattened photos. Pairs of slopes give the comparator's GBW (0.84 and 0.94 MHz) and the input voltage. The delay before the output leaves a rail is roughly inversely proportional to the overdrive. It behaves as if the op amp's internal integrator runs about 1 V past the rail while the output is saturated, and must come back before the output moves. Adding that one effect to the testbench reproduces every trace and every code, including the wrong one at 1.830 V. The plain model doesn't.

![Measured comparator output at 1.830 V against the testbench, with and without saturation](docs/img/comparator-model.png)

## Known limits and next steps

- **DC only:** a 74HC4066 for the track-and-hold switch would allow inputs up to about 500 Hz. LTspice says the hold capacitor would still settle in about 13 µs.
- **±1 LSB near thresholds:** inputs within about half an LSB of a threshold can be decided wrong, and saturation widens that window. A real comparator (for example the MCP6561, about 50 ns) would remove the problem and allow around 10–20 kS/s. With the op amp, longer slots (the `SLOT_CYCLES` parameter) trade speed for accuracy.
- **Reference:** the display assumes 3.300 V. Calibrating it (`VREF_MV = 3330`) or using a precision reference would remove the 0.9 % gain error.
- **Not captured:** the SPI frame was only checked in simulation.

## Repository layout

```
rtl/SAR_ADC_top.sv   top level: reset, synchronisers, SAR, DAC code, display, LEDs
rtl/sar_ctrl.sv      SAR state machine: TRACK and CONVERT, one bit per slot
rtl/mcp4921_dac.sv   SPI driver for the MCP4921 (mode 0, 16-bit frame)
rtl/tick_gen.sv      one-cycle clock enable every PERIOD clocks
rtl/sync2.sv         2-flip-flop synchroniser
rtl/bin2bcd.sv       binary to BCD (double dabble)
rtl/hexto7seg.sv     7-segment decoder
sim/tb_sar_adc.sv    Icarus Verilog testbench with DAC, comparator and T&H models
sim/run.sh           runs the testbench (sh sim/run.sh, add -DDUMP for a VCD)
ltspice/adc.asc      the July LTspice design (top level)
ltspice/*Symbol.*    its blocks: track-and-hold, DAC, SAR logic, output register (.asc and .asy)
ltspice/DAC.asc      the DAC on its own with test inputs (also sarLogic.asc, trackHold.asc)
SAR_ADC.sdc          timing constraints
docs/                circuit diagram (dc_test_circuit.svg) and the images in this README
```

**Building:** Quartus Prime Lite for the 10M50DAF484C7G. Add `rtl/*.sv` and `SAR_ADC.sdc`, set `SAR_ADC_top` as the top level, and use the standard DE10-Lite pin assignments for the clock, keys, switches, LEDs and displays. The five extra signals go on the Arduino header:

| Signal | Arduino pin | FPGA pin | Direction |
|---|---|---|---|
| `TH_CTRL` | D2 | PIN_AB7 | out (track-and-hold switch) |
| `COMP_IN` | D3 | PIN_AB8 | in (comparator, 3.3 V Schmitt trigger) |
| `DAC_CS` | D11 | PIN_AA19 | out |
| `DAC_SCK` | D12 | PIN_Y19 | out |
| `DAC_SDI` | D13 | PIN_AB20 | out |

**Simulating:** `sh sim/run.sh` with Icarus Verilog 12 or newer.
