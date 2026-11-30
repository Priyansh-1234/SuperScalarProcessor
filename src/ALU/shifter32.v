// Shifter module for 32 bit ALU
// @params:
//    * input1    : the value that will be shifted
//    * input2    : the variable value that will be used to shift
//    * shamt     : the value in the instruction used to shift
//    * shift_src : 0 uses shamt, 1 uses input2
//    * shift_func:
//                  - 00: do nothing
//                  - 01: shift left
//                  - 10: shift right
//                  - 11: shift right arithmetically
//    * result    : result of the shifter

module shifter32 (
    input  wire signed [31:0] input1,
    input  wire        [ 4:0] input2,
    input  wire        [ 4:0] shamt,
    input  wire               shift_src,
    input  wire        [ 1:0] shift_func,
    output reg signed  [31:0] result
);
  wire signed [31:0] shift_amt = (shift_src == 1'b0) ? shamt : input2;
  always @(*) begin
    case (shift_func)
      2'b00:   result = input1;
      2'b01:   result = input1 << shift_amt;
      2'b10:   result = input1 >> shift_amt;
      2'b11:   result = input1 >>> shift_amt;
      default: result = input1;
    endcase
  end
endmodule
