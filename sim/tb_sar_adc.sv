//------------------------------------------------------------------------------
// tb_sar_adc.sv - DC test of the SAR ADC with behavioural models of the analogue parts
//
//   MCP4921  : decodes the real SPI frames; VOUT = 3.3 V x code / 4096, slewing at
//              0.55 V/us (datasheet)
//   MCP6002  : comparator = open-loop op amp, modelled as an integrator with
//              GBW = 1 MHz and slew 0.6 V/us, output clamped to 0..3.3 V;
//              COMP_IN = 1 when its output is above 1.65 V
//   T&H      : wire link in place of S1, so V_HOLD follows VIN through R2 C1 (0.73 us)
//
// For each input voltage it waits 3 conversions and compares the code with the ideal
// mid-tread result round(VIN / LSB), and the decoded 7-segment display with
// code x 3300 / 256. Run with sim/run.sh (Icarus Verilog).
//------------------------------------------------------------------------------
`timescale 1ns / 1ps

module tb_sar_adc;
    localparam real VREF = 3.3;
    localparam real LSB  = VREF / 256.0;
    localparam real DT   = 20e-9;                    // analogue model step (s)
    localparam real PI   = 3.14159265358979;

    // ---- DUT, with the display refreshed every 0.5 ms so the sim can read it ----
    logic       clk     = 1'b0;
    logic [1:0] KEY     = 2'b11;
    logic [9:0] SW      = 10'b0;
    logic       COMP_IN = 1'b0;
    logic       TH_CTRL, DAC_CS, DAC_SCK, DAC_SDI;
    logic [7:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5;
    logic [9:0] LEDR;

    SAR_ADC_top #(.DISP_CYCLES(25_000)) dut (
        .MAX10_CLK1_50(clk), .KEY(KEY), .SW(SW), .COMP_IN(COMP_IN), .TH_CTRL(TH_CTRL),
        .DAC_CS(DAC_CS), .DAC_SCK(DAC_SCK), .DAC_SDI(DAC_SDI),
        .HEX0(HEX0), .HEX1(HEX1), .HEX2(HEX2), .HEX3(HEX3), .HEX4(HEX4), .HEX5(HEX5),
        .LEDR(LEDR));

    always #10 clk = ~clk;                           // 50 MHz

    // ---- MCP4921: SPI receiver (mode 0: SDI sampled on SCK rising edges) ----
    logic [15:0] spi_sr   = 16'b0;
    logic        in_frame = 1'b0;
    int          spi_bits = 0, frames = 0, bad_frames = 0;
    real         vdac = 0.0, vdac_target = 0.0;

    always @(negedge DAC_CS) begin
        in_frame = 1'b1;
        spi_bits = 0;
    end

    always @(posedge DAC_SCK)
        if (in_frame) begin
            spi_sr   = {spi_sr[14:0], DAC_SDI};
            spi_bits = spi_bits + 1;
        end

    always @(posedge DAC_CS)
        if (in_frame) begin
            in_frame = 1'b0;
            // expect A/B = 0, BUF = 0, GA_N = 1 (1x), SHDN_N = 1 (on)
            if (spi_bits == 16 && spi_sr[15:12] == 4'b0011) begin
                vdac_target = VREF * spi_sr[11:0] / 4096.0;
                frames      = frames + 1;
            end else begin
                bad_frames = bad_frames + 1;
                $display("%0t: bad SPI frame (%0d bits, config bits %b)", $time, spi_bits, spi_sr[15:12]);
            end
        end

    // ---- analogue parts, stepped every 20 ns ----
    real vin = 0.0, vhold = 0.0, vcomp = 0.0, dv;

    always #20 begin
        // T&H with a wire link for S1: V_HOLD follows VIN through 220 ohm and 3.3 nF
        vhold = vhold + (vin - vhold) * (DT / 0.73e-6);
        // DAC output amplifier: slew-rate limited at 0.55 V/us
        if      (vdac < vdac_target - 0.55e6 * DT) vdac = vdac + 0.55e6 * DT;
        else if (vdac > vdac_target + 0.55e6 * DT) vdac = vdac - 0.55e6 * DT;
        else                                       vdac = vdac_target;
        // comparator: open-loop op amp, dVout/dt = 2 pi GBW (V+ - V-), slew-limited
        dv = 2.0 * PI * 1.0e6 * (vhold - vdac) * DT;
        if (dv >  0.6e6 * DT) dv =  0.6e6 * DT;
        if (dv < -0.6e6 * DT) dv = -0.6e6 * DT;
        vcomp = vcomp + dv;
        if (vcomp > VREF) vcomp = VREF;
        if (vcomp < 0.0)  vcomp = 0.0;
        COMP_IN = (vcomp > 1.65);
    end

    // ---- read the 7-segment display back ----
    function automatic int seg2dig(input logic [6:0] s);
        case (s)
            7'b1000000: return 0;   7'b1111001: return 1;   7'b0100100: return 2;
            7'b0110000: return 3;   7'b0011001: return 4;   7'b0010010: return 5;
            7'b0000010: return 6;   7'b1111000: return 7;   7'b0000000: return 8;
            7'b0011000: return 9;
            default:    return -1000;
        endcase
    endfunction

    // ---- test: DC inputs ----
    localparam int NT = 12;
    real test_v [0:NT-1];
    int  ideal, got, mv_exp, mv_disp, errors = 0, exact = 0;

    initial begin
        test_v[0] = 0.000;   test_v[1]  = 0.004;   test_v[2]  = 0.050;   test_v[3]  = 0.500;
        test_v[4] = 1.000;   test_v[5]  = 1.2345;  test_v[6]  = 1.650;   test_v[7]  = 2.000;
        test_v[8] = 2.500;   test_v[9]  = 3.000;   test_v[10] = 3.250;   test_v[11] = 3.290;

`ifdef DUMP
        $dumpfile("out/tb_sar_adc.vcd");
        $dumpvars(0, tb_sar_adc);
`endif
        $display("  VIN (V)  ideal  code  error  display (V)");
        for (int k = 0; k < NT; k = k + 1) begin
            vin = test_v[k];
            repeat (3) @(posedge dut.result_valid);           // the new input reaches the result
            got   = dut.result;
            ideal = $rtoi(vin / LSB + 0.5);
            if (ideal > 255) ideal = 255;
            @(posedge dut.disp_tick);                         // wait for a display refresh
            repeat (2) @(posedge clk);
            mv_disp = 1000 * seg2dig(HEX3[6:0]) + 100 * seg2dig(HEX2[6:0])
                    +   10 * seg2dig(HEX1[6:0]) +       seg2dig(HEX0[6:0]);
            mv_exp  = (got * 3300 + 128) / 256;
            $display("  %7.4f   %4d  %4d   %+3d   %0d.%03d %s", vin, ideal, got, got - ideal,
                     mv_disp / 1000, mv_disp % 1000,
                     (mv_disp == mv_exp && HEX3[7] == 1'b0) ? "" : "<- display wrong");
            if (got == ideal) exact = exact + 1;
            if (got - ideal > 1 || ideal - got > 1 || mv_disp != mv_exp || HEX3[7] != 1'b0)
                errors = errors + 1;
        end
        $display("%0d of %0d codes exact, %0d failures (error > 1 LSB or wrong display)", exact, NT, errors);
        $display("%0d SPI frames, %0d bad frames", frames, bad_frames);
        $finish;
    end

endmodule
