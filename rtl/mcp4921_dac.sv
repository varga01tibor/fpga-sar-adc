//------------------------------------------------------------------------------
// mcp4921_dac.sv - SPI driver for the Microchip MCP4921 12-bit DAC (write only)
//
// A one-cycle 'start' pulse sends one 16-bit frame, MSB first, in SPI mode 0
// (SCK idles low, the DAC samples SDI on each rising edge of SCK):
//
//   bit:  15     14     13      12       11 .. 0
//         A/B    BUF    GA_N    SHDN_N   D11 .. D0
//         0      param  1 (1x)  1 (on)   code
//
// LDAC is tied low on the board, so VOUT = VREF x code / 4096 updates when CS goes
// high at the end of the frame; 'done' pulses for one clock cycle at that moment.
//
// SCK = f_clk / (2 x SCK_HALF): 5 MHz with SCK_HALF = 5 at 50 MHz, 3.4 us per frame.
// The MCP4921 allows up to 20 MHz, so keep SCK_HALF >= 2.
// VREF_BUF = 0 (unbuffered VREF) because VREF is wired to the 3.3 V supply: the
// buffered mode only accepts VREF up to VDD - 0.04 V (MCP4921 datasheet).
//------------------------------------------------------------------------------
module mcp4921_dac #(
    parameter int   SCK_HALF = 5,          // clk cycles per SCK half period
    parameter logic VREF_BUF = 1'b0        // 1 = buffered VREF input
)(
    input  logic        clk,
    input  logic        rst,
    input  logic        start,             // one-cycle pulse: send 'code' (ignored while busy)
    input  logic [11:0] code,
    output logic        busy,
    output logic        done,              // one-cycle pulse: CS has just gone high
    output logic        dac_cs_n,
    output logic        dac_sck,
    output logic        dac_sdi
);
    typedef enum logic [2:0] {IDLE, SCK_LO, SCK_HI, CS_HOLD, CS_GAP} state_t;
    state_t state;

    localparam int            DW       = (SCK_HALF > 1) ? $clog2(SCK_HALF) : 1;
    localparam logic [DW-1:0] DIV_LAST = SCK_HALF - 1;

    logic [DW-1:0] div;                    // clk cycles into the current half period
    logic [3:0]    nbit;                   // bits sent so far in this frame
    logic [15:0]   shreg;                  // frame, MSB on SDI
    logic          half_done;

    assign half_done = (div == DIV_LAST);
    assign busy      = (state != IDLE);
    assign dac_sdi   = shreg[15];

    always_ff @(posedge clk) begin
        done <= 1'b0;
        if (rst) begin
            state    <= IDLE;
            dac_cs_n <= 1'b1;
            dac_sck  <= 1'b0;
            div      <= '0;
            nbit     <= '0;
            shreg    <= '0;
        end else begin
            div <= half_done ? '0 : div + 1'b1;
            case (state)
                IDLE: begin
                    div <= '0;
                    if (start) begin
                        shreg    <= {1'b0, VREF_BUF, 1'b1, 1'b1, code};
                        nbit     <= '0;
                        dac_cs_n <= 1'b0;          // CS falls with the MSB already on SDI
                        state    <= SCK_LO;
                    end
                end
                SCK_LO:                            // SDI settles while SCK is low
                    if (half_done) begin
                        dac_sck <= 1'b1;           // rising edge: the DAC samples SDI
                        state   <= SCK_HI;
                    end
                SCK_HI:
                    if (half_done) begin
                        dac_sck <= 1'b0;
                        if (nbit == 4'd15)
                            state <= CS_HOLD;      // all 16 bits sent
                        else begin
                            shreg <= {shreg[14:0], 1'b0};   // next bit onto SDI
                            nbit  <= nbit + 1'b1;
                            state <= SCK_LO;
                        end
                    end
                CS_HOLD:                           // SCK low for a while before CS rises
                    if (half_done) begin
                        dac_cs_n <= 1'b1;          // the DAC latches the word: VOUT updates
                        done     <= 1'b1;
                        state    <= CS_GAP;
                    end
                CS_GAP:                            // minimum CS high time before the next frame
                    if (half_done)
                        state <= IDLE;
                default:
                    state <= IDLE;
            endcase
        end
    end

endmodule
