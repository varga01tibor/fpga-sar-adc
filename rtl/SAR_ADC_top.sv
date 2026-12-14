//------------------------------------------------------------------------------
// SAR_ADC_top.sv - 8-bit successive-approximation ADC on the DE10-Lite
//
// Analogue side (breadboard): MCP6002 half A = T&H input buffer, half B = comparator,
// MCP4921 on the shield = the SAR's DAC (VREF = the 3.3 V pin).
// FPGA side: SAR controller, SPI to the DAC, result on the 7-segment displays.
//
// Timing: one slot = 50 us. 2 slots tracking + 8 bit slots = 500 us -> 2 kS/s.
//
// HEX3..HEX0  input voltage as V.mmm      HEX5..HEX4  output code in hex
// LEDR[7:0]   output code                 LEDR[8] T&H tracking, LEDR[9] comparator
// KEY[0]      reset                       SW[0] = 1: T&H never holds (for the
//                                                   with/without T&H test later)
//------------------------------------------------------------------------------
module SAR_ADC_top #(
    parameter int SLOT_CYCLES = 2500,         // 50 us at 50 MHz
    parameter int TRACK_SLOTS = 2,            // 100 us of tracking
    parameter int DISP_CYCLES = 10_000_000,   // display refresh every 200 ms
    parameter int VREF_MV     = 3300          // DAC reference (the 3.3 V pin) in mV
)(
    input  logic       MAX10_CLK1_50,
    input  logic [1:0] KEY,
    input  logic [9:0] SW,
    input  logic       COMP_IN,               // comparator output (MCP6002 pin 7 via 1 kOhm)
    output logic       TH_CTRL,               // T&H switch control: 1 = track, 0 = hold
    output logic       DAC_CS, DAC_SCK, DAC_SDI,
    output logic [7:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5,
    output logic [9:0] LEDR
);
    localparam int NBITS = 8;

    logic clk;
    assign clk = MAX10_CLK1_50;

    // ---- reset: for 128 clocks after configuration, and while KEY[0] is held ----
    logic [7:0] por_count = 8'd0;
    logic       key_rst, rst;

    always @(posedge clk)
        if (!por_count[7]) por_count <= por_count + 8'd1;

    sync2 KEY_SYNC (.clk(clk), .d(~KEY[0]), .q(key_rst));
    assign rst = ~por_count[7] | key_rst;

    // ---- asynchronous inputs ----
    logic comp, bypass_th;
    sync2 COMP_SYNC (.clk(clk), .d(COMP_IN), .q(comp));
    sync2 SW0_SYNC  (.clk(clk), .d(SW[0]),   .q(bypass_th));

    // ---- SAR controller ----
    logic             slot_tick, th_track, dac_load, result_valid;
    logic [NBITS-1:0] trial, result;

    tick_gen #(.PERIOD(SLOT_CYCLES)) SLOT_TICK (.clk(clk), .rst(rst), .tick(slot_tick));

    sar_ctrl #(.NBITS(NBITS), .TRACK_SLOTS(TRACK_SLOTS)) SAR (
        .clk(clk), .rst(rst), .slot_tick(slot_tick), .comp(comp),
        .th_track(th_track), .trial(trial), .dac_load(dac_load),
        .result(result), .result_valid(result_valid));

    assign TH_CTRL = th_track | bypass_th;

    // ---- DAC: 12-bit code = trial x 16 - 8 ----
    // Each trial voltage sits half an 8-bit LSB below the code, so the comparator
    // thresholds fall at (n - 1/2) LSB and the result is the nearest code, not the
    // code below (a mid-tread quantiser: code n means n x 12.9 mV).
    logic [11:0] dac_code;
    assign dac_code = (trial == '0) ? 12'd0 : {trial, 4'b0000} - 12'd8;

    mcp4921_dac #(.SCK_HALF(5)) DAC (
        .clk(clk), .rst(rst), .start(dac_load), .code(dac_code),
        .busy(), .done(),
        .dac_cs_n(DAC_CS), .dac_sck(DAC_SCK), .dac_sdi(DAC_SDI));

    // ---- display: refreshed every DISP_CYCLES so the digits are readable ----
    logic             disp_tick;
    logic [NBITS-1:0] shown;
    logic [19:0]      mv_x256;
    logic [15:0]      mv;
    logic [19:0]      bcd;

    tick_gen #(.PERIOD(DISP_CYCLES)) DISP_TICK (.clk(clk), .rst(rst), .tick(disp_tick));

    always_ff @(posedge clk)
        if (rst)            shown <= '0;
        else if (disp_tick) shown <= result;

    assign mv_x256 = shown * VREF_MV + 128;          // mV x 256, +128 rounds the /256
    assign mv      = {4'b0000, mv_x256[19:8]};       // mV = code x VREF / 256

    bin2bcd #(.BITS(16), .DIGITS(5)) BCD (.bin(mv), .bcd(bcd));

    hexto7seg SEG0 (.in(bcd[3:0]),   .out(HEX0[6:0]));   // mV
    hexto7seg SEG1 (.in(bcd[7:4]),   .out(HEX1[6:0]));
    hexto7seg SEG2 (.in(bcd[11:8]),  .out(HEX2[6:0]));
    hexto7seg SEG3 (.in(bcd[15:12]), .out(HEX3[6:0]));   // V
    hexto7seg SEG4 (.in(shown[3:0]), .out(HEX4[6:0]));   // code, hex
    hexto7seg SEG5 (.in(shown[7:4]), .out(HEX5[6:0]));

    assign HEX3[7] = 1'b0;                               // decimal point on: "V.mmm"
    assign HEX0[7] = 1'b1;
    assign HEX1[7] = 1'b1;
    assign HEX2[7] = 1'b1;
    assign HEX4[7] = 1'b1;
    assign HEX5[7] = 1'b1;

    // ---- LEDs ----
    assign LEDR[7:0] = result;
    assign LEDR[8]   = TH_CTRL;
    assign LEDR[9]   = comp;

endmodule
