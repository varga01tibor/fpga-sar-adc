//------------------------------------------------------------------------------
// hexto7seg.sv - 4-bit value to 7-segment pattern (DE10-Lite: segments active low)
// From my Lab 3. out[6:0] = segments g f e d c b a, active low (0 = lit):
// out[0] top, out[1] top right, out[2] bottom right, out[3] bottom,
// out[4] bottom left, out[5] top left, out[6] middle.
//------------------------------------------------------------------------------
module hexto7seg	(
	input  logic [3:0]	in,		
	output logic [6:0]	out		
	);
	always_comb
	  case (in)
		4'h0: out = 7'b1000000;
		4'h1: out = 7'b1111001;
		4'h2: out = 7'b0100100;
		4'h3: out = 7'b0110000;
		4'h4: out = 7'b0011001;
		4'h5: out = 7'b0010010;
		4'h6: out = 7'b0000010;
		4'h7: out = 7'b1111000;
		4'h8: out = 7'b0000000;
		4'h9: out = 7'b0011000;
		4'ha: out = 7'b0001000;
		4'hb: out = 7'b0000011;
		4'hc: out = 7'b1000110;
		4'hd: out = 7'b0100001;
		4'he: out = 7'b0000110;
		4'hf: out = 7'b0001110;
	  endcase
endmodule
