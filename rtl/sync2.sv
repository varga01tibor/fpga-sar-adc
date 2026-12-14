//------------------------------------------------------------------------------
// sync2.sv - two flip-flop synchroniser
//
// For inputs that change with no relation to the clock (comparator output,
// push buttons, slide switches). If the first flip-flop goes metastable it has a
// whole clock period to settle before the second one samples it. q = d, 2 clocks late.
//------------------------------------------------------------------------------
module sync2 (
    input  logic clk,
    input  logic d,
    output logic q
);
    logic meta;

    always_ff @(posedge clk) begin
        meta <= d;
        q    <= meta;
    end

endmodule
