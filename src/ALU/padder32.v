// Padder module for 32 bit ALU
// @params:
//    * imm     : value to be padded with 16 0's
//    * result  : result of the padder module

module padder32 (
    input  wire signed [15:0] imm,
    output wire signed [31:0] result
);
  assign result = {{16{imm[15]}}, imm[15:0]};
endmodule
