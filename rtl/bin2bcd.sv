//------------------------------------------------------------------------------
// bin2bcd.sv - binary to BCD with the double-dabble (shift and add 3) algorithm
//
// Combinational. The input bits are shifted in one at a time, MSB first. Before
// each shift, every BCD digit that is 5 or more gets 3 added, so that when the
// shift doubles it, it carries into the next digit exactly when it reaches 10.
//
//   bcd = {digit[DIGITS-1], ..., digit[1], digit[0]}, digit[0] = units
//   DIGITS must be large enough for 2^BITS - 1 (16 bits -> 5 digits).
//------------------------------------------------------------------------------
module bin2bcd #(
    parameter int BITS   = 16,
    parameter int DIGITS = 5
)(
    input  logic [BITS-1:0]     bin,
    output logic [4*DIGITS-1:0] bcd
);
    function automatic logic [4*DIGITS-1:0] double_dabble(input logic [BITS-1:0] b);
        logic [4*DIGITS-1:0] acc;
        acc = '0;
        for (int i = BITS - 1; i >= 0; i = i - 1) begin
            for (int d = 0; d < DIGITS; d = d + 1)
                if (acc[4*d +: 4] >= 4'd5)
                    acc[4*d +: 4] = acc[4*d +: 4] + 4'd3;
            acc = {acc[4*DIGITS-2:0], b[i]};
        end
        return acc;
    endfunction

    assign bcd = double_dabble(bin);

endmodule
