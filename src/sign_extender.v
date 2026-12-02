// Sign extender
// To extend the immediate value of the instruction
//
// @params:
//      * imm    : 16-bit signed immediate from the instruction
//      * result : 32-bit sign-extended value

module sign_extender (
    input  wire signed [15:0] imm,
    output wire signed [31:0] result
);
  assign result = {{16{imm[15]}}, imm};
endmodule
