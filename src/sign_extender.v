// Sign extender
// To extend the immediate value of the instruction

module sign_extender (
    input  wire signed [15:0] imm,
    output wire signed [31:0] result
);
  assign result = {{16{imm[15]}}, imm};
endmodule
