//------------------------------------------------------------------------------
// sar_ctrl.sv - successive-approximation (binary search) controller
//
// A conversion is split into slots, one slot_tick apart (50 us in this design):
//   TRACK   : TRACK_SLOTS slots with th_track = 1, the hold capacitor follows VIN
//   CONVERT : NBITS slots with th_track = 0 (hold), one bit per slot, MSB first
//
// At the start of each bit slot the trial code (the bits decided so far, plus the
// bit under test set to 1) is sent to the DAC. At the end of the slot the comparator
// says whether VIN is above that DAC voltage:
//   comp = 1 (V_hold > V_dac): keep the bit       comp = 0: clear it
// After the LSB, the code is the result: result_valid pulses for one clock and the
// T&H goes back to tracking. Conversion time = (TRACK_SLOTS + NBITS) slots.
//------------------------------------------------------------------------------
module sar_ctrl #(
    parameter int NBITS       = 8,
    parameter int TRACK_SLOTS = 2
)(
    input  logic             clk,
    input  logic             rst,
    input  logic             slot_tick,     // one-cycle pulse at each slot boundary
    input  logic             comp,          // synchronised comparator output
    output logic             th_track,      // to the T&H switch: 1 = track, 0 = hold
    output logic [NBITS-1:0] trial,         // code for the DAC
    output logic             dac_load,      // one-cycle pulse: send 'trial' to the DAC
    output logic [NBITS-1:0] result,        // last finished conversion
    output logic             result_valid   // one-cycle pulse when 'result' updates
);
    localparam int               IW         = (NBITS > 1) ? $clog2(NBITS) : 1;
    localparam int               SW         = $clog2(TRACK_SLOTS + 1);
    localparam logic [IW-1:0]    MSB_IDX    = NBITS - 1;
    localparam logic [SW-1:0]    LAST_TRACK = TRACK_SLOTS - 1;
    localparam logic [NBITS-1:0] ONE        = 1;

    typedef enum logic {TRACK, CONVERT} state_t;
    state_t state;

    logic [IW-1:0]    idx;                  // bit under test
    logic [SW-1:0]    slots;                // track slots done so far
    logic [NBITS-1:0] decided;              // trial with the bit under test decided

    assign decided  = comp ? trial : (trial & ~(ONE << idx));
    assign th_track = (state == TRACK);

    always_ff @(posedge clk) begin
        dac_load     <= 1'b0;
        result_valid <= 1'b0;
        if (rst) begin
            state  <= TRACK;
            slots  <= '0;
            idx    <= MSB_IDX;
            trial  <= '0;
            result <= '0;
        end else if (slot_tick) begin
            case (state)
                TRACK:
                    if (slots == LAST_TRACK) begin      // tracking over: hold, try the MSB
                        state    <= CONVERT;
                        slots    <= '0;
                        idx      <= MSB_IDX;
                        trial    <= ONE << MSB_IDX;
                        dac_load <= 1'b1;
                    end else
                        slots <= slots + 1'b1;
                CONVERT:
                    if (idx == '0) begin                // LSB decided: conversion done
                        result       <= decided;
                        result_valid <= 1'b1;
                        trial        <= decided;
                        state        <= TRACK;
                    end else begin                      // decide this bit, try the next one
                        trial    <= decided | (ONE << (idx - 1'b1));
                        idx      <= idx - 1'b1;
                        dac_load <= 1'b1;
                    end
                default:
                    state <= TRACK;
            endcase
        end
    end

endmodule
