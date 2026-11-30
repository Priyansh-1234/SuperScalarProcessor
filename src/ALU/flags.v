// Flags for the processor.
// Supports the zero and sign flag.
//      * zero: all the bits of the last arithmetic are 0.
//      * sign: the sign bit (MSB) is set.
//
// @params:
//      * clk         : clock at which the flags are updated
//      * rst         : resetting the flags
//      * alu_result  : result of the alu
//      * arithmetic  : whether the instruction was an arithmetic instruction
//      * zero        : zero flag
//      * sign        : sign flag

module flags (
    input  wire        clk,
    input  wire        rst,
    input  wire [31:0] alu_result,
    input  wire        arithmetic,
    output reg         zero,
    output reg         sign
);
  always @(posedge clk or posedge rst) begin
    if (rst) begin
      zero <= 1'b0;
      sign <= 1'b0;
    end else if (arithmetic) begin
      zero <= ~(|(alu_result));
      sign <= alu_result[31];
    end
  end
endmodule
